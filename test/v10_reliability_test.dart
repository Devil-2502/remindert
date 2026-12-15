import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 5.2 nhóm 1: độ tin cậy lời nhắc (trần ~500 lời nhắc của Android, đặt lại
/// nhanh, không xoá khay thông báo, widget sau nút trên thông báo) và nhóm 2
/// phần thói quen (giờ yên tĩnh, nút "Đã làm").
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final calls = <String>[];
  final scheduled = <int, Map>{};
  var pending = <int>[];
  var active = <int>[];
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  setUpAll(() async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments;
      final id = args is Map ? args['id'] : args;
      calls.add('${call.method}:$id');
      if (call.method == 'zonedSchedule' && args is Map) scheduled[args['id'] as int] = args;
      return switch (call.method) {
        'areNotificationsEnabled' || 'canScheduleExactNotifications' => true,
        'pendingNotificationRequests' => [
            for (final p in pending) {'id': p, 'title': '', 'body': '', 'payload': ''},
          ],
        'getActiveNotifications' => [
            for (final a in active) {'id': a, 'channelId': 'reminders'},
          ],
        _ => null,
      };
    });
    await initTimezone();
  });

  late Directory dir;
  final db = AppDatabase.instance;
  final svc = NotificationService.instance;
  final now = DateTime(2026, 12, 9, 10);
  // Plugin thông báo chỉ nhận giờ ở tương lai thật, nên phần đặt nhắc dùng giờ thật.
  final real = DateTime.now();

  setUp(() async {
    calls.clear();
    scheduled.clear();
    pending = [];
    active = [];
    svc
      ..nagEvery = 0
      ..nagCount = 3
      ..nagHighOnly = false
      ..quiet = QuietHours.off;
    await db.close();
    dir = await Directory.systemTemp.createTemp('v10_rel');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Task task(int id, DateTime due, {bool done = false, List<int> extra = const []}) => Task(
        id: id,
        title: 'Việc $id',
        dueAt: due,
        done: done,
        extraReminders: extra,
        createdAt: real,
      );

  int zoned() => calls.where((c) => c.startsWith('zonedSchedule')).length;

  group('Trần lời nhắc của Android', () {
    test('việc xa hơn 14 ngày: chưa hẹn giờ nhưng vẫn báo là đã đặt', () async {
      final far = task(1, real.add(const Duration(days: 30)));
      final r = await svc.schedule(far, now: real);
      expect(r.status, ScheduleStatus.scheduled);
      expect(r.at, far.dueAt);
      expect(zoned(), 0);
      final near = task(2, real.add(const Duration(days: 13)));
      await svc.schedule(near, now: real);
      expect(scheduled.containsKey(2), isTrue);
    });

    test('nhắc lại chỉ đặt sẵn cho lời nhắc trong 3 ngày tới', () async {
      svc
        ..nagEvery = 10
        ..nagCount = 5;
      await svc.schedule(task(1, real.add(const Duration(hours: 2))), now: real);
      expect(scheduled.keys.where((id) => id >= 1800000000).length, 5);
      scheduled.clear();
      await svc.schedule(task(2, real.add(const Duration(days: 5))), now: real);
      expect(scheduled.keys.where((id) => id >= 1800000000), isEmpty);
      expect(scheduled.containsKey(2), isTrue);
    });

    test('đặt lại toàn bộ 200 việc có nhắc lại: không vượt ngân sách, việc gần nhất được đặt trước', () async {
      svc
        ..nagEvery = 5
        ..nagCount = 5;
      // Thứ tự lộn xộn để kiểm tra việc sắp xếp.
      final tasks = [
        for (var i = 200; i >= 1; i--) task(i, real.add(Duration(minutes: 30 * i)), extra: const [10, 60]),
      ];
      await svc.rescheduleAll(tasks, now: real);
      expect(zoned(), lessThanOrEqualTo(taskAlarmBudget));
      expect(svc.lastSkippedByBudget, greaterThan(0));
      expect(scheduled.containsKey(1), isTrue, reason: 'Việc gần nhất phải có lời nhắc');
      expect(scheduled.containsKey(200), isFalse, reason: 'Việc xa nhất bị bỏ khi hết chỗ');
      // Lần đặt riêng lẻ sau đó không bị giới hạn.
      calls.clear();
      await svc.schedule(task(500, real.add(const Duration(hours: 1))), now: real);
      expect(scheduled.containsKey(500), isTrue);
    });

    test('đặt lại toàn bộ bỏ qua việc đã xong, không huỷ từng việc', () async {
      final tasks = [
        for (var i = 1; i <= 50; i++) task(i, real.subtract(Duration(days: i)), done: true),
        task(100, real.add(const Duration(hours: 3))),
      ];
      await svc.rescheduleAll(tasks, now: real);
      expect(calls.where((c) => c.startsWith('cancel:')), isEmpty);
      expect(scheduled.keys, [100]);
    });

    test('rescheduleOrder: gần trước, bỏ việc xong / xoá / không giờ nhắc', () {
      final list = rescheduleOrder([
        task(1, real.add(const Duration(days: 2))),
        task(2, real.add(const Duration(hours: 1))),
        task(3, real.add(const Duration(hours: 1)), done: true),
        Task(id: 4, title: 'Không hạn', createdAt: real),
        task(5, real.add(const Duration(hours: 1))).copyWith(deletedAt: real),
      ], real);
      expect([for (final t in list) t.id], [2, 1]);
    });
  });

  group('Không xoá thông báo đang nằm trên khay', () {
    test('chỉ huỷ lời nhắc đang hẹn, giữ thông báo đang hiện, không gọi cancelAll', () async {
      pending = [7, 8, 1500000008];
      active = [1500000008, 42];
      await svc.rescheduleAll(const [], now: now);
      expect(calls, contains('cancel:7'));
      expect(calls, contains('cancel:8'));
      expect(calls, isNot(contains('cancel:1500000008')));
      expect(calls, isNot(contains('cancel:42')));
      expect(calls.where((c) => c.startsWith('cancelAll')), isEmpty);
    });
  });

  group('Nạp lại lời nhắc hằng ngày', () {
    test('mở app ngày mới: đặt lại với lý do "daily", cùng ngày thì không lặp', () async {
      var clock = now;
      final s = AppState()
        ..clock = (() => clock)
        ..timezoneProbe = (() async => 'Asia/Ho_Chi_Minh');
      await s.load();
      await s.checkEnvironment(); // Lần đầu: "update".
      await s.checkEnvironment();
      expect(s.rescheduleLog.length, 1);
      clock = now.add(const Duration(days: 1));
      await s.checkEnvironment();
      expect(s.rescheduleLog.first.reason, 'daily');
      expect(s.rescheduleLog.first.reasonText, contains('hằng ngày'));
      await s.checkEnvironment();
      expect(s.rescheduleLog.length, 2);
    });
  });

  group('Widget sau khi bấm nút trên thông báo lúc app tắt', () {
    test('ghi tệp dữ liệu widget hoàn chỉnh (qua tệp tạm), không còn tệp tạm', () async {
      await db.insertTask(Task(title: 'Gọi mẹ', dueAt: DateTime.now().add(const Duration(minutes: 30)), createdAt: now));
      await pushWidgetsViaFile(dir: dir.path);
      final f = File('${dir.path}/$widgetPushFile');
      expect(f.existsSync(), isTrue);
      expect(File('${dir.path}/$widgetPushFile.tmp').existsSync(), isFalse);
      final data = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      expect(data['open_count'], 1);
      expect((data['tasks'] as List).first['title'], 'Gọi mẹ');
    });
  });

  group('Thói quen', () {
    test('lời nhắc trong giờ yên tĩnh dời tới lúc hết giờ yên tĩnh', () {
      final h = Habit(id: 1, name: 'Đọc sách', target: 1, reminderMinute: 23 * 60, createdAt: DateTime(2026, 11, 1));
      const quiet = QuietHours(on: true, from: 22 * 60, to: 7 * 60);
      final items = habitWeeklyReminders(h, now, doneToday: false, quiet: quiet);
      expect(items.length, 7);
      for (final (_, at) in items) {
        expect(at.hour, 7);
        expect(at.minute, 0);
        expect(at.isAfter(now), isTrue);
      }
      // Không bật giờ yên tĩnh thì giữ 23:00.
      expect(habitWeeklyReminders(h, now, doneToday: false).first.$2.hour, 23);
    });

    test('thông báo thói quen có nút "Đã làm" và dùng chế độ chính xác khi được phép', () async {
      await svc.permissions();
      final h = Habit(id: 3, name: 'Thiền', kind: HabitKind.minutes, target: 10, reminderMinute: 20 * 60, createdAt: DateTime(2026, 11, 1));
      await svc.scheduleHabit(h, now, doneToday: false);
      final args = scheduled[habitNotificationId(3, now.weekday - 1)]!;
      final details = jsonEncode(args['platformSpecifics']);
      expect(details, contains('exactAllowWhileIdle'));
      expect(details, contains(actionHabitDone));
      expect(details, contains('Đã làm 10 phút'));
    });

    test('bấm "Đã làm": thói quen đếm +1, thói quen phút cộng đủ mục tiêu', () async {
      final count = await db.saveHabit(Habit(name: 'Uống nước', target: 8, createdAt: DateTime(2026, 11, 1)));
      final mins = await db.saveHabit(Habit(name: 'Thiền', kind: HabitKind.minutes, target: 10, createdAt: DateTime(2026, 11, 1)));
      expect(await logHabitFromNotification(count.id!, now: now), isTrue);
      expect(await logHabitFromNotification(count.id!, now: now), isTrue);
      expect(await logHabitFromNotification(mins.id!, now: now), isTrue);
      final logs = await db.getHabitLogs();
      expect(logs[count.id]![dayKey(now)], 2);
      expect(logs[mins.id]![dayKey(now)], 10);
      expect(await logHabitFromNotification(999, now: now), isFalse);
      expect(habitIdFromPayload('habit:12'), 12);
      expect(habitIdFromPayload('12'), isNull);
    });
  });
}
