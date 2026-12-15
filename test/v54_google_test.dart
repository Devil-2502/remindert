import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/calendar_export.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:app_remind/google/drive_backup.dart';
import 'package:app_remind/google/google_auth.dart';
import 'package:app_remind/online/auth.dart';
import 'package:app_remind/online/config.dart';
import 'package:app_remind/online/http.dart';
import 'package:app_remind/screens/google_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

class FakeAuth implements GoogleAuth {
  FakeAuth({this.configured = true, this.signedIn = false});
  @override
  final bool configured;
  bool signedIn;
  bool granted = true;
  int interactiveAsks = 0;

  @override
  GoogleUser? get user => signedIn ? const GoogleUser(email: 'ban@gmail.com', name: 'Bạn') : null;
  @override
  Future<GoogleUser?> restore() async => user;
  @override
  Future<GoogleUser> signIn() async {
    signedIn = true;
    return user!;
  }

  @override
  Future<void> signOut() async => signedIn = false;
  @override
  Future<String?> driveToken({bool interactive = false}) async {
    if (interactive) interactiveAsks++;
    return signedIn && granted ? 'tok' : null;
  }

  @override
  Future<String?> idToken() async => signedIn ? 'id-token' : null;
}

/// Drive giả trong bộ nhớ: appDataFolder với list / upload / tải / xoá.
class FakeDrive implements RawHttp {
  final files = <String, (String, List<int>, DateTime)>{};
  var next = 0;
  var clock = DateTime.utc(2026, 12, 10);
  int? failWith;

  @override
  Future<RawReply> send(String method, Uri url, {Map<String, String> headers = const {}, List<int>? body}) async {
    if (headers['Authorization'] != 'Bearer tok') return const RawReply(401, []);
    if (failWith != null) return RawReply(failWith!, utf8.encode('{"error":{"message":"storageQuotaExceeded"}}'));
    final segs = url.pathSegments;
    if (method == 'POST') {
      // Tách phần metadata JSON và phần nội dung gzip từ multipart.
      final text = latin1.decode(body!);
      final meta = jsonDecode(RegExp(r'\r\n\r\n(\{.*?\})\r\n').firstMatch(text)!.group(1)!) as Map;
      expect(meta['parents'], ['appDataFolder']);
      final start = text.indexOf('application/gzip\r\n\r\n') + 'application/gzip\r\n\r\n'.length;
      final end = text.lastIndexOf('\r\n--');
      final id = 'f${next++}';
      clock = clock.add(const Duration(minutes: 1));
      files[id] = (meta['name'] as String, body.sublist(start, end), clock);
      return RawReply(200, utf8.encode(jsonEncode({'id': id, 'name': meta['name'], 'modifiedTime': clock.toIso8601String()})));
    }
    if (method == 'DELETE') {
      files.remove(segs.last);
      return const RawReply(204, []);
    }
    if (url.queryParameters['alt'] == 'media') {
      final f = files[segs.last];
      return f == null ? const RawReply(404, []) : RawReply(200, f.$2);
    }
    expect(url.queryParameters['spaces'], 'appDataFolder');
    return RawReply(200, utf8.encode(jsonEncode({
      'files': [
        for (final e in files.entries)
          {'id': e.key, 'name': e.value.$1, 'modifiedTime': e.value.$3.toIso8601String(), 'size': '${e.value.$2.length}'},
      ],
    })));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  setUpAll(() async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'areNotificationsEnabled' || 'canScheduleExactNotifications' => true,
        'pendingNotificationRequests' || 'getActiveNotifications' => <Object>[],
        _ => null,
      };
    });
    await initTimezone();
  });

  late Directory dir;
  final db = AppDatabase.instance;
  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('v54_google');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  group('Sao lưu Google Drive', () {
    test('sao lưu, giữ 7 bản, tải về khôi phục đúng dữ liệu', () async {
      final drive = FakeDrive();
      var now = DateTime(2026, 12, 10, 9);
      final s = AppState()
        ..clock = (() => now)
        ..google = FakeAuth(signedIn: true)
        ..driveHttp = drive;
      await db.insertTask(Task(title: 'Nộp báo cáo', createdAt: now));
      await db.setSetting('google_email', 'ban@gmail.com');
      await s.load();
      await s.initGoogle();
      expect(s.googleUser?.email, 'ban@gmail.com');
      expect(drive.files.length, 1, reason: 'mở app lần đầu: sao lưu ngay');
      // Cùng ngày: không sao lưu lại.
      await s.maybeDriveBackup();
      expect(drive.files.length, 1);
      for (var i = 1; i <= 8; i++) {
        now = now.add(const Duration(days: 1));
        expect(await s.maybeDriveBackup(), isTrue);
      }
      expect(drive.files.length, 7);
      expect(drive.files.values.every((f) => RegExp(r'^remindert-\d{8}-\d{4}\.json\.gz$').hasMatch(f.$1)), isTrue);

      // Xoá việc rồi khôi phục từ bản mới nhất trên Drive.
      await s.deleteForever((await db.getTasks()).first);
      await db.deleteTask((await db.getTasks()).isEmpty ? -1 : (await db.getTasks()).first.id!);
      final list = await s.driveBackups();
      expect(list.first.modified.isAfter(list.last.modified), isTrue);
      final r = await s.restoreFromDrive(list.first);
      expect(r.tasks, 1);
      expect(s.tasks.single.title, 'Nộp báo cáo');
    });

    test('Drive đầy / hết phiên: báo lỗi rõ, không báo thành công giả', () async {
      final drive = FakeDrive()..failWith = 403;
      final auth = FakeAuth(signedIn: true);
      final s = AppState()
        ..clock = (() => DateTime(2026, 12, 10, 9))
        ..google = auth
        ..driveHttp = drive;
      await db.setSetting('google_email', 'ban@gmail.com');
      await s.load();
      await s.initGoogle();
      expect(s.driveError, contains('đầy'));
      expect(s.driveLastAt, isNull);
      drive.failWith = null;
      auth.granted = false;
      expect(await s.maybeDriveBackup(force: true), isFalse);
      expect(s.driveError, contains('đăng nhập'));
      expect(auth.interactiveAsks, greaterThan(0), reason: 'bấm "Sao lưu ngay" thì được hỏi cấp quyền');
    });

    test('chưa đăng nhập hoặc bản app chưa cấu hình: không làm gì', () async {
      final s = AppState()
        ..google = FakeAuth(configured: false)
        ..driveHttp = FakeDrive();
      await db.setSetting('google_email', 'ban@gmail.com');
      await s.load();
      await s.initGoogle();
      expect(s.googleUser, isNull);
      expect(await s.maybeDriveBackup(), isTrue);
      expect(await s.maybeDriveBackup(force: true), isFalse);
    });

    test('5.4.1: đã liên kết nhưng chưa cho phép Drive: báo rõ, không tự hỏi, không thử lại ngầm', () async {
      final drive = FakeDrive();
      final auth = FakeAuth(signedIn: true)..granted = false;
      final s = AppState()
        ..clock = (() => DateTime(2026, 12, 10, 9))
        ..google = auth
        ..driveHttp = drive;
      await db.setSetting('google_email', 'ban@gmail.com');
      await s.load();
      await s.initGoogle();
      expect(s.driveNeedsConsent, isTrue);
      expect(s.driveError, AppState.driveConsentMessage);
      expect(auth.interactiveAsks, 0, reason: 'mở app không được bật bảng xin quyền');
      expect(await s.maybeDriveBackup(), isFalse);
      expect(auth.interactiveAsks, 0);
      // Người dùng bấm "Cho phép lưu vào Drive".
      auth.granted = true;
      expect(await s.maybeDriveBackup(force: true), isTrue);
      expect(s.driveNeedsConsent, isFalse);
      expect(drive.files.length, 1);
    });

    test('5.4.1: chưa từng liên kết thì mở app không gọi Google', () async {
      final auth = FakeAuth(signedIn: true);
      final s = AppState()
        ..google = auth
        ..driveHttp = FakeDrive();
      await s.load();
      await s.initGoogle();
      expect(s.googleUser, isNull);
    });

    test('đăng nhập rồi bỏ liên kết', () async {
      final auth = FakeAuth();
      final s = AppState()
        ..google = auth
        ..driveHttp = FakeDrive();
      await s.load();
      await s.googleSignIn();
      expect(s.googleUser, isNotNull);
      expect(auth.interactiveAsks, 1, reason: 'xin quyền Drive ngay khi người dùng bấm đăng nhập');
      await s.googleSignOut();
      expect(s.googleUser, isNull);
    });
  });

  group('Đưa việc sang lịch', () {
    final now = DateTime(2026, 12, 10, 9);
    Task task(int id, {DateTime? due, bool done = false, int dur = 0, String title = 'Việc'}) =>
        Task(id: id, title: '$title $id', dueAt: due, done: done, durationMin: dur, createdAt: now);

    test('chỉ việc chưa xong, có hạn, trong 60 ngày; hạn chót là sự kiện 15 phút', () {
      final plan = planCalendarExport([
        task(1, due: DateTime(2026, 12, 11, 10)),
        task(2, due: DateTime(2026, 12, 11, 12), dur: 60),
        task(3, due: DateTime(2026, 12, 11, 10), done: true),
        task(4),
        task(5, due: DateTime(2027, 3, 1)),
      ], {}, now);
      expect([for (final u in plan.upserts) u['key']], ['1', '2']);
      final a = plan.upserts.first;
      expect(a['end'], DateTime(2026, 12, 11, 10).millisecondsSinceEpoch);
      expect(a['begin'], DateTime(2026, 12, 11, 9, 45).millisecondsSinceEpoch);
      expect(plan.upserts[1]['begin'], DateTime(2026, 12, 11, 11).millisecondsSinceEpoch);
    });

    test('không đổi gì thì không ghi; sửa tên thì sửa sự kiện cũ; xong thì xoá', () {
      final t = task(1, due: DateTime(2026, 12, 11, 10));
      final links = {1: CalendarLink(77, eventHash(t))};
      expect(planCalendarExport([t], links, now).isEmpty, isTrue);
      final renamed = planCalendarExport([t.copyWith(title: 'Tên mới')], links, now);
      expect(renamed.upserts.single['eventId'], 77);
      final done = planCalendarExport([t.copyWith(done: true)], links, now);
      expect(done.deletes, [77]);
      expect(parseLinks(encodeLinks(links))[1]!.eventId, 77);
    });

    test('AppState: bật, ghi, xong việc thì xoá sự kiện, tắt thì dọn sạch', () async {
      final calls = <(List<Map<String, Object?>>, List<int>)>[];
      var nextEv = 100;
      final s = AppState()
        ..clock = (() => now)
        ..calendarApply = (cal, ups, dels) async {
          calls.add((ups, dels));
          return {for (final u in ups) u['key']! as String: (u['eventId'] as int?) ?? nextEv++};
        };
      final t = await db.insertTask(Task(title: 'Họp nhóm', dueAt: DateTime(2026, 12, 11, 14), createdAt: now));
      await s.load();
      await s.enableCalendarExport(const WritableCalendar(id: 5, name: 'Cá nhân', account: 'ban@gmail.com', google: true));
      expect(calls.single.$1.single['title'], 'Họp nhóm');
      expect(s.calendarExportCount, 1);
      // Mở lại app: liên kết còn, không ghi lại.
      final again = AppState()
        ..clock = (() => now)
        ..calendarApply = s.calendarApply;
      await again.load();
      await again.syncCalendarExport();
      expect(calls.length, 1);
      await db.updateTask((await db.getTask(t.id!))!.copyWith(done: true));
      await again.load();
      await again.syncCalendarExport();
      expect(calls.last.$2, [100]);
      expect(again.calendarExportCount, 0);
      await again.disableCalendarExport();
      expect(again.calendarExportOn, isFalse);
    });
  });

  group('Giao diện', () {
    for (final scale in [1.0, 2.0]) {
      testWidgets('màn Google: chưa cấu hình / đã liên kết, không tràn ở 320dp chữ ${(scale * 100).toInt()}%', (tester) async {
        final s = sampleState()..google = FakeAuth(configured: false);
        await pumpApp(tester, const GoogleScreen(), state: s, size: const Size(320, 1600), textScale: scale);
        expect(find.textContaining('chưa được cấu hình'), findsOneWidget);
        expect(find.text('Hiện việc trong Google Calendar'), findsOneWidget);
        final s2 = sampleState()
          ..google = FakeAuth(signedIn: true)
          ..googleUser = const GoogleUser(email: 'ban@gmail.com', name: 'Bạn')
          ..driveLastAt = DateTime(2026, 12, 10, 8);
        await pumpApp(tester, const GoogleScreen(), state: s2, size: const Size(320, 1400), textScale: scale);
        expect(find.text('ban@gmail.com'), findsOneWidget);
        expect(find.text('Sao lưu ngay'), findsOneWidget);
        expect(find.textContaining('10/12/2026'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });

  test('đăng nhập đồng bộ online bằng Google: gửi ID token đúng dạng', () async {
    final http = _TokenHttp();
    final store = MemorySessionStore();
    final auth = OnlineAuth(const OnlineConfig(supabaseUrl: 'https://x.supabase.co', anonKey: 'anon'),
        http: http, store: store, clock: () => DateTime(2026, 12, 10));
    await auth.signInWithIdToken('google', 'id-token');
    expect(http.url!.queryParameters['grant_type'], 'id_token');
    expect(http.body, {'provider': 'google', 'id_token': 'id-token'});
    expect(auth.session!.email, 'ban@gmail.com');
    expect(store.value, isNotNull);
  });
}

class _TokenHttp implements JsonHttp {
  Uri? url;
  Object? body;
  @override
  Future<HttpReply> send(String method, Uri url, {Map<String, String> headers = const {}, Object? body}) async {
    this.url = url;
    this.body = body;
    return const HttpReply(200, '{"access_token":"t","refresh_token":"r","expires_in":3600,"user":{"id":"u","email":"ban@gmail.com"}}');
  }
}
