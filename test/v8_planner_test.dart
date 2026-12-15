import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/countdown.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/deps.dart';
import 'package:app_remind/data/lunar.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// GĐ5: việc chờ việc khác, đếm ngược âm lịch, gom việc cuối ngày, báo thức.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  final db = AppDatabase.instance;
  final now = DateTime(2026, 12, 9, 10);

  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('v8_plan');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  group('Việc chờ việc khác', () {
    test('phát hiện vòng chờ', () {
      final deps = {2: {1}, 3: {2}};
      expect(createsCycle(deps, 1, 3), isTrue); // 1 chờ 3, mà 3 chờ 2 chờ 1.
      expect(createsCycle(deps, 4, 3), isFalse);
      expect(createsCycle(deps, 5, 5), isTrue);
    });

    test('B chờ A: chưa đặt nhắc; A xong thì B mở khoá; không tạo được vòng', () async {
      final a = await db.insertTask(Task(title: 'A', createdAt: now));
      final b = await db.insertTask(Task(title: 'B', dueAt: DateTime.now().add(const Duration(days: 1)), createdAt: now));
      await db.setDeps(b.id!, {a.id!});
      expect(await db.isWaiting(b.id!), isTrue);
      expect((await NotificationService.instance.schedule(b)).status, ScheduleStatus.waiting);
      // Bật "vẫn nhắc khi đang chờ" thì không chặn.
      expect((await NotificationService.instance.schedule(b.copyWith(remindWhileWaiting: true))).status,
          isNot(ScheduleStatus.waiting));
      await expectLater(db.setDeps(a.id!, {b.id!}), throwsA(isA<DependencyCycle>()));

      await completeAndSchedule(a.id!, now: now);
      expect(await db.isWaiting(b.id!), isFalse);
      expect((await NotificationService.instance.schedule(b)).status, isNot(ScheduleStatus.waiting));
    });

    test('A vào thùng rác thì B hết chờ; khôi phục A thì B chờ lại', () async {
      final state = AppState()..clock = () => now;
      await state.load();
      final a = await db.insertTask(Task(title: 'Mua vé', createdAt: now));
      final b = await db.insertTask(Task(title: 'Đi tàu', createdAt: now));
      await db.setDeps(b.id!, {a.id!});
      await state.load();
      expect(state.waitingOn(state.taskById(b.id!)!).map((t) => t.title), ['Mua vé']);
      expect(state.dependentsOf(state.taskById(a.id!)!).map((t) => t.title), ['Đi tàu']);
      expect(state.canWaitOn(state.taskById(a.id!)!, state.taskById(b.id!)!), isFalse);
      await state.deleteTask(state.taskById(a.id!)!);
      expect(state.waitingOn(state.taskById(b.id!)!), isEmpty);
      await state.restoreTask(a);
      expect(state.waitingOn(state.taskById(b.id!)!), hasLength(1));
    });

    test('báo thức và "vẫn nhắc khi chờ" được lưu', () async {
      final t = await db.insertTask(Task(title: 'Uống thuốc', alarm: true, remindWhileWaiting: true, createdAt: now));
      final back = (await db.getTask(t.id!))!;
      expect(back.alarm, isTrue);
      expect(back.remindWhileWaiting, isTrue);
      expect(taskIdFromPayload('alarm:${t.id}'), t.id);
      expect(OpenTarget.parse('alarm:7'), isA<OpenAlarm>());
    });
  });

  group('Âm lịch', () {
    test('Tết và tháng nhuận đúng', () {
      expect(solarToLunar(DateTime(2026, 2, 17)), const LunarDate(1, 1, 2026));
      expect(solarToLunar(DateTime(2025, 1, 29)), const LunarDate(1, 1, 2025));
      expect(solarToLunar(DateTime(2023, 3, 22)), const LunarDate(1, 2, 2023, leap: true));
      expect(lunarToSolar(1, 1, 2027), DateTime(2027, 2, 6));
      expect(lunarToSolar(15, 8, 2026), DateTime(2026, 9, 25));
      expect(lunarToSolar(1, 6, 2025, leap: true), DateTime(2025, 7, 25));
      expect(lunarToSolar(1, 6, 2026, leap: true), isNull); // 2026 không nhuận tháng 6.
      expect(canChiYear(2026), 'Bính Ngọ');
    });

    test('sinh nhật âm lịch đã qua năm nay thì đếm sang năm sau', () {
      final c = Countdown(name: 'Giỗ ông', month: 3, day: 10, lunar: true, createdAt: now);
      expect(c.nextDate(now), DateTime(2027, 4, 16));
      expect(c.daysLeft(now), 128);
      // Đúng ngày: còn 0 ngày, không nhảy sang năm sau.
      expect(c.daysLeft(DateTime(2027, 4, 16, 20)), 0);
    });

    test('tháng nhuận không có thì dùng tháng thường; 30 không có thì dùng 29', () {
      expect(lunarAnniversary(5, 2, 2024, leap: true), lunarToSolar(5, 2, 2024));
      final d = lunarAnniversary(30, 12, 2026);
      expect(solarToLunar(d).month, 12);
    });
  });

  group('Đếm ngược', () {
    test('29/2 vào năm không nhuận dùng 28/2; sự kiện một lần đã qua thì âm', () {
      final b = Countdown(name: 'SN', month: 2, day: 29, createdAt: now);
      expect(b.nextDate(now), DateTime(2027, 2, 28));
      final once = Countdown(name: 'Thi', year: 2026, month: 12, day: 1, yearly: false, createdAt: now);
      expect(once.daysLeft(now), -8);
      expect(daysLeftLabel(-8), 'Đã qua 8 ngày');
    });

    test('nhắc trước 1 ngày và 1 tuần lúc 8 giờ', () {
      final c = Countdown(name: 'SN mẹ', month: 12, day: 20, remind: const [1, 7], createdAt: now);
      expect(c.reminderTimes(now).map((r) => r.$3), [DateTime(2026, 12, 19, 8), DateTime(2026, 12, 13, 8)]);
      // Mốc 1 tuần đã qua thì bỏ.
      expect(c.reminderTimes(DateTime(2026, 12, 15)).map((r) => r.$2), [1]);
    });

    test('lưu, hiện trên Hôm nay, có trong sao lưu', () async {
      final state = AppState()..clock = () => now;
      await state.load();
      await state.saveCountdown(Countdown(name: 'Sinh nhật mẹ', month: 3, day: 10, lunar: true, year: 1970, remind: const [7], createdAt: now));
      await state.saveCountdown(Countdown(name: 'Ẩn', month: 12, day: 25, onToday: false, createdAt: now));
      expect(state.todayCountdowns.map((c) => c.name), ['Sinh nhật mẹ']);
      expect(state.countdowns.first.yearsAt(now), 57);
      final backup = jsonDecode(jsonEncode(await state.exportData())) as Map<String, dynamic>;
      validateBackup(backup, currentVersion: AppDatabase.version);
      await (await db.db).delete('countdowns');
      await state.restore(backup);
      expect(state.countdowns.map((c) => c.name), containsAll(['Sinh nhật mẹ', 'Ẩn']));
      expect(state.countdowns.firstWhere((c) => c.lunar).remind, [7]);
    });
  });

  group('Gom việc cuối ngày', () {
    test('chỉ nhắc khi còn việc; đã qua giờ thì sang mai', () {
      expect(nextRoundup(now, 21 * 60, (_) => 0), isNull);
      expect(nextRoundup(now, 21 * 60, (_) => 2), (DateTime(2026, 12, 9, 21), 2));
      expect(nextRoundup(DateTime(2026, 12, 9, 22), 21 * 60, (_) => 1)!.$1, DateTime(2026, 12, 10, 21));
    });

    test('dời việc trễ sang mai giữ giờ và lời nhắc', () async {
      final state = AppState()..clock = () => now;
      await state.load();
      final t = await db.insertTask(
          Task(title: 'Gọi điện', dueAt: DateTime(2026, 12, 9, 15), remindBefore: 15, createdAt: now));
      await state.load();
      final r = await state.moveTasksToDay([t.id!], DateTime(2026, 12, 10));
      expect(r.changed, 1);
      final moved = state.taskById(t.id!)!;
      expect(moved.dueAt, DateTime(2026, 12, 10, 15));
      expect(moved.remindAt, DateTime(2026, 12, 10, 14, 45));
    });
  });
}
