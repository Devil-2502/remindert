import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/auto_backup.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/countdown.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/period_stats.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

/// GĐ6: thống kê tuần/tháng, Ngày nhẹ nhàng, sao lưu tự động, CSV, widget.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  final db = AppDatabase.instance;
  final now = DateTime(2026, 12, 9, 10); // Thứ Tư.

  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('v8_ext');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  group('Thống kê tuần / tháng', () {
    test('khoảng tuần bắt đầu thứ Hai, tháng bắt đầu ngày 1', () {
      expect(periodRange(StatsPeriod.week, now), (DateTime(2026, 12, 7), DateTime(2026, 12, 14)));
      expect(periodRange(StatsPeriod.week, now, offset: -1).$1, DateTime(2026, 11, 30));
      expect(periodRange(StatsPeriod.month, now), (DateTime(2026, 12, 1), DateTime(2027, 1, 1)));
      expect(periodRange(StatsPeriod.month, DateTime(2027, 1, 15), offset: -1).$1, DateTime(2026, 12, 1));
    });

    test('việc xong, phút tập trung, thói quen theo lịch tách ngày làm thêm, giờ hiệu quả', () {
      Task done(int d, int h) => Task(title: 'x', done: true, completedAt: DateTime(2026, 12, d, h), createdAt: now);
      final habit = Habit(id: 1, name: 'Đọc', daysMask: 1 | 4, target: 1, createdAt: DateTime(2026, 11, 1)); // T2, T4.
      final st = PeriodStats.compute(
        start: DateTime(2026, 12, 7),
        end: DateTime(2026, 12, 14),
        now: now,
        tasks: [done(7, 9), done(8, 9), done(9, 15), Task(title: 'bỏ', done: true, skipped: true, completedAt: now, createdAt: now)],
        habits: [habit],
        habitLogs: {
          1: {dayKey(DateTime(2026, 12, 7)): 1, dayKey(DateTime(2026, 12, 8)): 1},
        },
        focus: [
          FocusSession(startedAt: DateTime(2026, 12, 8, 9), endedAt: DateTime(2026, 12, 8, 9, 25), plannedSec: 1500, actualSec: 1500, completed: true),
          FocusSession(isBreak: true, startedAt: DateTime(2026, 12, 8, 10), endedAt: DateTime(2026, 12, 8, 10, 5), plannedSec: 300, actualSec: 300, completed: true),
        ],
      );
      expect(st.tasksDone, 3);
      expect(st.donePerDay, [1, 1, 1, 0, 0, 0, 0]);
      expect(st.focusMin, 25);
      // T2 7/12 và T4 9/12 theo lịch (đến hôm nay): đạt 1/2. T3 8/12 là làm thêm.
      expect(st.habitScheduled, 2);
      expect(st.habitDoneScheduled, 1);
      expect(st.habitExtra, 1);
      expect(st.bestHour, 9);
      expect(st.activeDays, 3);
      expect(st.describeChart('tuần này'), contains('3 việc xong'));
      expect(st.comments(null, 'tuần này'), isNotEmpty);
      expect(st.comments(null, 'tuần này').join(' '), isNot(contains('chuỗi')));
    });

    test('kỳ trống vẫn có lời nhẹ nhàng', () {
      final st = PeriodStats.compute(
          start: DateTime(2026, 12, 7), end: DateTime(2026, 12, 14), now: now, tasks: const [], habits: const [], habitLogs: const {}, focus: const []);
      expect(st.comments(null, 'tuần này'), ['Kỳ này nhẹ nhàng. Nghỉ ngơi cũng là một phần của kế hoạch.']);
      expect(st.habitRate, isNull);
    });
  });

  group('Ngày nhẹ nhàng', () {
    test('tối đa 3 việc, ưu tiên ba việc quan trọng, tự tắt sang ngày mới', () async {
      final s = sampleState(now: now);
      expect(s.gentleToday, isFalse);
      final open = [...s.overdue, ...s.today];
      expect(open.length, greaterThan(3));
      final picks = s.gentleTasks;
      expect(picks.length, 3);
      expect(picks.first.priority, Priority.high);
    });

    test('lưu theo ngày', () async {
      final s = AppState()..clock = () => now;
      await s.load();
      await s.setGentleToday(true);
      expect(s.gentleToday, isTrue);
      final next = AppState()..clock = () => now.add(const Duration(days: 1));
      await next.load();
      expect(next.gentleToday, isFalse);
    });
  });

  group('Sao lưu tự động', () {
    test('đến hạn sau 7 ngày', () {
      expect(autoBackupDue(null, now), isTrue);
      expect(autoBackupDue(now.subtract(const Duration(days: 6)), now), isFalse);
      expect(autoBackupDue(now.subtract(const Duration(days: 7)), now), isTrue);
    });

    test('giữ 4 bản mới nhất, bản nào cũng khôi phục được', () async {
      await db.insertTask(Task(title: 'Giữ tôi', createdAt: now));
      for (var i = 0; i < 6; i++) {
        await db.writeAutoBackup(now.add(Duration(days: 7 * i)));
      }
      final list = await db.listAutoBackups();
      expect(list.length, 4);
      expect(list.first.at, now.add(const Duration(days: 35)));
      final data = jsonDecode(await File(list.last.path).readAsString());
      validateBackup(data, currentVersion: AppDatabase.version);
      expect((data['tasks'] as List).single['title'], 'Giữ tôi');
    });

    test('AppState chỉ sao lưu khi đến hạn và nhớ thời điểm', () async {
      final s = AppState()..clock = () => now;
      await s.load();
      expect(await s.maybeAutoBackup(), isTrue);
      expect(s.lastAutoBackupAt, now);
      s.clock = () => now.add(const Duration(days: 3));
      await s.maybeAutoBackup();
      expect((await s.autoBackups()).length, 1);
      final again = AppState()..clock = () => now;
      await again.load();
      expect(again.lastAutoBackupAt, now);
    });
  });

  group('CSV', () {
    test('thoát dấu phẩy, ngoặc kép, xuống dòng; có BOM; bỏ ghi chú bí mật', () {
      final csv = tasksCsv([
        Task(title: 'Mua "rau", thịt', description: 'dòng 1\ndòng 2', dueAt: DateTime(2026, 12, 9, 8), createdAt: now),
      ], const []);
      expect(csv.startsWith('﻿'), isTrue);
      expect(csv, contains('"Mua ""rau"", thịt"'));
      expect(csv, contains('"dòng 1\ndòng 2"'));
      expect(csv, contains('2026-12-09 08:00'));
      final n = notesCsv([
        Note(title: 'Công khai', updatedAt: now),
        Note(title: '', secret: true, cipher: 'abc', updatedAt: now),
      ]);
      expect(n.trim().split('\n').length, 2); // Tiêu đề cột + 1 ghi chú.
    });
  });

  group('Widget', () {
    test('có bản ngày mai và đếm ngược; ẩn nội dung thì không gửi tên', () {
      final s = sampleState(now: now)
        ..countdowns = [Countdown(id: 1, name: 'Sinh nhật mẹ', month: 12, day: 20, createdAt: now)];
      final p = widgetPayload(s);
      expect((p['countdowns'] as List).single, containsPair('days', 11));
      final next = p['next'] as Map;
      expect(next['day'], dayKey(DateTime(2026, 12, 10)));
      expect((next['countdowns'] as List).single, containsPair('days', 10));
      s.widgetPrivate = true;
      final q = widgetPayload(s);
      expect((q['countdowns'] as List).single['name'], '');
      expect(((q['next'] as Map)['tasks'] as List).every((t) => (t as Map)['title'] == ''), isTrue);
    });

    test('nút xong trên widget mở đúng việc', () {
      expect(OpenTarget.parse('done:12'), isA<OpenWidgetDone>().having((o) => o.id, 'id', 12));
      expect(OpenTarget.parse('countdowns'), isA<OpenCountdowns>());
    });
  });
}
