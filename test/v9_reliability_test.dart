import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/background.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:app_remind/screens/battery_guide.dart';
import 'package:app_remind/screens/reminder_check.dart';
import 'package:app_remind/version.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

/// 5.1 GĐ0: đặt lại lời nhắc sau khởi động lại / đổi giờ / cập nhật,
/// màn "Kiểm tra lời nhắc" và hướng dẫn pin theo hãng.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  final db = AppDatabase.instance;
  final now = DateTime(2026, 12, 9, 10);

  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('v9_rel');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  AppState newState({String? tz = 'Asia/Ho_Chi_Minh'}) => AppState()
    ..clock = (() => now)
    ..timezoneProbe = (() async => tz);

  group('Nhật ký đặt lại lời nhắc', () {
    test('ghi rồi đọc lại đúng, bỏ qua dữ liệu hỏng', () {
      final list = [RescheduleLogEntry(now, 'boot', 5, 1), RescheduleLogEntry(now, 'timezone', 2, 0)];
      final back = RescheduleLogEntry.parseList(RescheduleLogEntry.encodeList(list));
      expect(back.length, 2);
      expect(back.first.reason, 'boot');
      expect(back.first.failed, 1);
      expect(back.first.reasonText, 'Sau khi khởi động lại máy');
      expect(RescheduleLogEntry.parseList('không phải json'), isEmpty);
      expect(RescheduleLogEntry.parseList(null), isEmpty);
    });
  });

  group('Đặt lại lời nhắc khi môi trường đổi', () {
    test('lần đầu mở bản 5.1 (vừa cập nhật): đặt lại một lần, lần sau không lặp lại', () async {
      await db.insertTask(Task(title: 'Nộp bài', dueAt: now.add(const Duration(hours: 2)), createdAt: now));
      final s = newState();
      await s.load();
      await s.checkEnvironment();
      expect(s.rescheduleLog.length, 1);
      expect(s.rescheduleLog.first.reason, 'update');
      expect(await db.getSetting('last_build'), '$appBuild');
      expect(await db.getSetting('last_tz'), 'Asia/Ho_Chi_Minh');
      await s.checkEnvironment();
      expect(s.rescheduleLog.length, 1, reason: 'Không đổi gì thì không đặt lại');
    });

    test('đổi múi giờ: đặt lại với lý do múi giờ', () async {
      final s = newState();
      await s.load();
      await s.checkEnvironment();
      s.timezoneProbe = () async => 'Asia/Tokyo';
      await s.checkEnvironment();
      expect(s.rescheduleLog.first.reason, 'timezone');
      expect(await db.getSetting('last_tz'), 'Asia/Tokyo');
    });

    test('không đọc được múi giờ: không đặt lại vì múi giờ, không lỗi', () async {
      final s = newState(tz: null);
      await s.load();
      await s.checkEnvironment();
      await s.checkEnvironment();
      expect(s.rescheduleLog.length, 1); // Chỉ lần "vừa cập nhật".
    });

    test('nhật ký giữ tối đa 8 lần, mới nhất trước, còn sau khi mở lại app', () async {
      final s = newState();
      await s.load();
      for (var i = 0; i < 10; i++) {
        await s.rescheduleAll(reason: i.isEven ? 'boot' : 'time');
      }
      expect(s.rescheduleLog.length, 8);
      expect(s.rescheduleLog.first.reason, 'time');
      final again = newState();
      await again.load();
      expect(again.rescheduleLog.length, 8);
    });

    test('chạy nền sau khởi động lại máy: dồn việc lặp bị lỡ, ghi nhật ký "boot"', () async {
      // Việc lặp hằng ngày, lần gần nhất đã qua 3 ngày khi máy tắt.
      final past = now.subtract(const Duration(days: 3));
      await db.insertTask(Task(
        title: 'Uống thuốc',
        dueAt: past,
        rule: const RepeatRule(kind: Repeat.daily),
        repeatAnchor: past,
        createdAt: past,
      ));
      final s = newState();
      await s.load();
      await rescheduleInBackground(s, 'boot');
      expect(s.rescheduleLog.first.reason, 'boot');
      expect(await db.getSetting('last_tz'), 'Asia/Ho_Chi_Minh');
      final open = s.tasks.where((t) => !t.done && t.title == 'Uống thuốc').toList();
      expect(open.length, 1, reason: 'Chỉ một lần lặp đang mở');
      expect(open.single.dueAt!.isAfter(past), isTrue, reason: 'Đã dồn sang lần lặp mới');
    });
  });

  group('Màn Kiểm tra lời nhắc', () {
    test('liệt kê đúng mục thiếu: thông báo tắt, kênh bị tắt, tối ưu pin là "nên chỉnh"', () {
      const diag = DeviceDiagnostics(
        sdk: 34,
        manufacturer: 'Xiaomi',
        notifications: true,
        channels: {'reminders': 0},
        exact: false,
        ignoringBattery: false,
      );
      final items = buildCheckItems(diag: diag, perm: const PermissionInfo(), alarmsEnabled: true, usesAlarms: true);
      bool? ok(String id) => items.firstWhere((i) => i.id == id).ok;
      expect(ok('notifications'), isTrue);
      expect(ok('channel'), isFalse);
      expect(ok('exact'), isFalse);
      expect(ok('background'), isTrue);
      expect(items.firstWhere((i) => i.id == 'battery').soft, isTrue);
      expect(items.any((i) => i.id == 'fullscreen'), isTrue);
      expect(diag.brand, BatteryBrand.xiaomi);
    });

    test('không có việc báo thức thì không hỏi quyền toàn màn hình; không rõ máy thì "Không rõ"', () {
      final items = buildCheckItems(
          diag: null, perm: const PermissionInfo(notifications: false), alarmsEnabled: true, usesAlarms: false);
      expect(items.any((i) => i.id == 'fullscreen'), isFalse);
      expect(items.any((i) => i.id == 'channel'), isFalse);
      expect(items.firstWhere((i) => i.id == 'notifications').ok, isFalse);
      expect(items.firstWhere((i) => i.id == 'battery').ok, isNull);
    });

    test('đọc kết quả từ Android', () {
      final d = DeviceDiagnostics.fromMap({
        'sdk': 35,
        'manufacturer': 'samsung',
        'model': 'SM-A556',
        'notifications': true,
        'channels': {'reminders': 4, 'alarms_v1': 0},
        'exact': true,
        'fullScreen': false,
        'ignoringBattery': true,
        'backgroundRestricted': false,
      });
      expect(d.brand, BatteryBrand.samsung);
      expect(d.channelOff('alarms_v1'), isTrue);
      expect(d.channelOff('reminders'), isFalse);
      expect(d.fullScreen, isFalse);
    });

    test('nhận diện hãng', () {
      expect(batteryBrandOf('Redmi'), BatteryBrand.xiaomi);
      expect(batteryBrandOf('POCO'), BatteryBrand.xiaomi);
      expect(batteryBrandOf('OPPO'), BatteryBrand.oppo);
      expect(batteryBrandOf('OnePlus'), BatteryBrand.oppo);
      expect(batteryBrandOf('realme'), BatteryBrand.realme);
      expect(batteryBrandOf('vivo'), BatteryBrand.vivo);
      expect(batteryBrandOf('Google'), BatteryBrand.other);
    });

    test('chạm thông báo thử mở màn Kiểm tra lời nhắc', () {
      expect(OpenTarget.parse(testPayload), isA<OpenCheck>());
      final a = OpenTarget.parse(testAlarmPayload);
      expect(a, isA<OpenCheck>());
      expect((a as OpenCheck).fromAlarm, isTrue);
      expect(OpenTarget.parse('alarm:12'), isA<OpenAlarm>());
    });

    testWidgets('hiện đủ mục ở 320dp, chữ 200%, không tràn', (tester) async {
      await pumpApp(tester, const ReminderCheckScreen(fromTest: true),
          size: const Size(320, 640), textScale: 2, settle: false);
      // Kiểm thử không có Android: nạp xong thì vòng chờ biến mất.
      for (var i = 0; i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Bạn vừa chạm vào thông báo thử'), findsOneWidget);
      expect(find.text('Quyền gửi thông báo', skipOffstage: false), findsOneWidget);
    });
  });

  group('Hướng dẫn pin', () {
    test('mỗi hãng có 1–3 bước, mỗi bước có dòng tô sáng', () {
      for (final b in BatteryBrand.values) {
        final g = guideFor(b);
        expect(g.brand, b);
        expect(g.steps.length, inInclusiveRange(1, 3));
        for (final s in g.steps) {
          expect(s.rows.any((r) => r.highlight), isTrue, reason: '${g.name}: ${s.text}');
        }
      }
    });

    for (final dark in [false, true]) {
      testWidgets('đổi hãng, 320dp chữ 200% ${dark ? 'tối' : 'sáng'}: không tràn', (tester) async {
        await pumpApp(tester, const BatteryGuideScreen(initial: BatteryBrand.oppo),
            size: const Size(320, 640), textScale: 2, dark: dark);
        expect(tester.takeException(), isNull);
        for (final label in ['Xiaomi', 'Samsung', 'Vivo', 'Realme', 'Máy khác']) {
          await tester.ensureVisible(find.widgetWithText(ChoiceChip, label, skipOffstage: false));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(ChoiceChip, label));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  });
}
