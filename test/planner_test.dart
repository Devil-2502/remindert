import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' show AndroidFlutterLocalNotificationsPlugin;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Kiểm thử dữ liệu mới của bản 5: thùng rác, khối thời gian, thói quen,
/// tập trung, mẫu việc và sao lưu các bảng mới.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final calls = <String>[];
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  setUpAll(() async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments;
      final id = args is Map ? args['id'] : args;
      calls.add('${call.method}:$id');
      return switch (call.method) {
        'areNotificationsEnabled' || 'canScheduleExactNotifications' => true,
        _ => null,
      };
    });
    await initTimezone();
  });

  late Directory dir;
  final db = AppDatabase.instance;
  final created = DateTime(2026, 1, 1);

  setUp(() async {
    calls.clear();
    await db.close();
    dir = await Directory.systemTemp.createTemp('reminder_v5');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  AppState stateAt(DateTime now) => AppState()..clock = () => now;

  group('Nâng cấp cơ sở dữ liệu', () {
    test('Từ phiên bản 2 lên 5: giữ việc cũ, có bảng thói quen / tập trung / mẫu', () async {
      final path = AppDatabase.pathOverride!;
      final old = await databaseFactoryFfi.openDatabase(path,
          options: OpenDatabaseOptions(
            version: 2,
            onCreate: (d, v) async {
              await d.execute('''CREATE TABLE tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
                description TEXT NOT NULL DEFAULT '', due_at INTEGER, priority INTEGER NOT NULL DEFAULT 1,
                repeat_rule INTEGER NOT NULL DEFAULT 0, done INTEGER NOT NULL DEFAULT 0, tag TEXT NOT NULL DEFAULT '',
                note_id INTEGER, remind_before INTEGER NOT NULL DEFAULT 0, completed_at INTEGER, created_at INTEGER NOT NULL)''');
              await d.execute('''CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
                content TEXT NOT NULL DEFAULT '', tag TEXT NOT NULL DEFAULT '', pinned INTEGER NOT NULL DEFAULT 0,
                updated_at INTEGER NOT NULL)''');
              await d.execute('''CREATE TABLE subtasks (id INTEGER PRIMARY KEY AUTOINCREMENT, task_id INTEGER NOT NULL,
                title TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0, position INTEGER NOT NULL DEFAULT 0)''');
              await d.execute(
                  'CREATE TABLE tags (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, color INTEGER NOT NULL)');
            },
          ));
      await old.insert('tasks', {'title': 'Việc cũ', 'due_at': DateTime(2026, 5, 1, 9).millisecondsSinceEpoch, 'created_at': 0});
      await old.insert('notes', {'title': 'Ghi chú cũ', 'updated_at': 0});
      await old.close();

      final t = (await db.getTasks()).single;
      expect(t.title, 'Việc cũ');
      expect(t.durationMin, 0);
      expect(t.deletedAt, isNull);
      final n = (await db.getNotes()).single;
      expect(n.color, 0);
      expect(n.notebook, '');
      expect(await db.getHabits(), isEmpty);
      expect(await db.getTemplates(), isEmpty);
      expect(await db.getFocusSessions(), isEmpty);
    });
  });

  group('Thùng rác', () {
    test('Xoá chuyển vào thùng rác, lấy lại còn nguyên checklist và lời nhắc', () async {
      final now = DateTime.now();
      final t = await db.insertTask(Task(
          title: 'Nộp hồ sơ', dueAt: now.add(const Duration(days: 1)), remindBefore: 30, createdAt: created));
      await db.replaceSubtasks(t.id!, const [Subtask(title: 'Photo CMND')]);
      final state = stateAt(now);
      await state.load();
      await state.deleteTask(state.taskById(t.id!)!);
      expect(state.tasks, isEmpty);
      expect(state.trash.single.title, 'Nộp hồ sơ');
      expect(calls, contains('cancel:${t.id}'));

      calls.clear();
      await state.restoreTask(state.trash.single);
      expect(state.tasks.single.title, 'Nộp hồ sơ');
      expect(state.trash, isEmpty);
      expect(state.subtasks[t.id]!.single.title, 'Photo CMND');
      expect(calls, contains('zonedSchedule:${t.id}'));
    });

    test('Tự dọn việc đã ở thùng rác quá 30 ngày, giữ việc mới xoá', () async {
      final now = DateTime(2026, 12, 8, 9);
      final a = await db.insertTask(Task(title: 'cũ', createdAt: created));
      final b = await db.insertTask(Task(title: 'mới', createdAt: created));
      await db.trashTask(a.id!, now.subtract(const Duration(days: 31)));
      await db.trashTask(b.id!, now.subtract(const Duration(days: 2)));
      expect(await db.purgeTrash(now), 1);
      expect((await db.getTrash()).single.title, 'mới');
    });

    test('Việc lặp trong thùng rác không bị dồn lần lặp và không được đặt nhắc lại', () async {
      final due = DateTime(2026, 3, 1, 8);
      final t = await db.insertTask(Task(
          title: 'lặp', dueAt: due, rule: const RepeatRule(kind: Repeat.daily), repeatAnchor: due, createdAt: created));
      await db.trashTask(t.id!, DateTime(2026, 3, 1));
      expect(await db.rollForward(DateTime(2026, 3, 10)), isEmpty);
      expect((await db.getTrash()).single.dueAt, due);
    });

    test('Dọn sạch thùng rác', () async {
      final state = stateAt(DateTime(2026, 12, 8));
      final t = await db.insertTask(Task(title: 'x', createdAt: created));
      await db.trashTask(t.id!, DateTime(2026, 12, 8));
      await state.load();
      expect(await state.emptyTrash(), 1);
      expect(state.trash, isEmpty);
      expect(await db.getTask(t.id!), isNull);
    });
  });

  group('Khối thời gian', () {
    test('Giờ bắt đầu = hạn − thời lượng; nhắc trước tính từ giờ bắt đầu', () {
      final t = Task(title: 'Học', dueAt: DateTime(2026, 12, 9, 10), durationMin: 90, remindBefore: 15, createdAt: created);
      expect(t.isBlock, isTrue);
      expect(t.startAt, DateTime(2026, 12, 9, 8, 30));
      expect(t.remindAt, DateTime(2026, 12, 9, 8, 15));
      final deadline = Task(title: 'Nộp', dueAt: DateTime(2026, 12, 9, 10), remindBefore: 15, createdAt: created);
      expect(deadline.isBlock, isFalse);
      expect(deadline.remindAt, DateTime(2026, 12, 9, 9, 45));
    });

    test('Cảnh báo trùng giờ (chỉ cảnh báo, không chặn)', () async {
      await db.insertTask(Task(title: 'Họp', dueAt: DateTime(2026, 12, 9, 10), durationMin: 60, createdAt: created));
      await db.insertTask(Task(title: 'Nộp', dueAt: DateTime(2026, 12, 9, 9, 30), createdAt: created));
      final state = stateAt(DateTime(2026, 12, 8));
      await state.load();
      final probe = Task(title: 'Gọi', dueAt: DateTime(2026, 12, 9, 9, 45), durationMin: 30, createdAt: created);
      expect(state.overlapsWith(probe).map((t) => t.title), ['Họp']);
      final later = Task(title: 'Gọi', dueAt: DateTime(2026, 12, 9, 11), durationMin: 60, createdAt: created);
      expect(state.overlapsWith(later), isEmpty, reason: 'kết thúc 10:00 = bắt đầu 10:00 không tính là trùng');
    });

    test('Lần lặp kế tiếp giữ thời lượng', () async {
      final due = DateTime(2026, 3, 2, 9);
      final t = await db.insertTask(Task(
          title: 'Chạy bộ',
          dueAt: due,
          durationMin: 45,
          rule: const RepeatRule(kind: Repeat.daily),
          repeatAnchor: due,
          createdAt: created));
      final r = await db.completeTask(t.id!, DateTime(2026, 3, 2, 10));
      expect(r.created!.durationMin, 45);
      expect(r.created!.startAt, DateTime(2026, 3, 3, 8, 15));
    });
  });

  group('Tìm kiếm', () {
    test('Không phân biệt có dấu / không dấu, tìm cả trong checklist', () async {
      final t = await db.insertTask(Task(title: 'Họp nhóm dự án', createdAt: created));
      await db.insertTask(Task(title: 'Đi chợ', createdAt: created));
      await db.replaceSubtasks(t.id!, const [Subtask(title: 'In tài liệu')]);
      final state = stateAt(DateTime(2026, 12, 8));
      await state.load();
      expect(state.searchTasks('hop nhom').single.title, 'Họp nhóm dự án');
      expect(state.searchTasks('DI CHO').single.title, 'Đi chợ');
      expect(state.searchTasks('tai lieu').single.title, 'Họp nhóm dự án');
    });
  });

  group('Thói quen', () {
    final habit = Habit(id: 1, name: 'Đọc sách', daysMask: 0x1F, target: 1, createdAt: DateTime(2026, 11, 1)); // T2–T6.

    test('Chuỗi bỏ qua ngày nghỉ; hôm nay chưa làm không làm đứt chuỗi', () {
      // 8/12/2026 là thứ Ba. Làm T6 4/12, T2 7/12; T7, CN là ngày nghỉ.
      final logs = {20261204: 1, 20261207: 1};
      final s = HabitStats.compute(habit, logs, DateTime(2026, 12, 8, 7));
      expect(s.doneToday, isFalse);
      expect(s.streak, 2);
      expect(s.weekPlanned, 5);
      expect(s.weekDone, 1);
      final after = HabitStats.compute(habit, {...logs, 20261208: 1}, DateTime(2026, 12, 8, 20));
      expect(after.streak, 3);
      expect(after.doneToday, isTrue);
    });

    test('Bỏ một ngày cần làm thì chuỗi bắt đầu lại', () {
      final s = HabitStats.compute(habit, {20261203: 1, 20261207: 1}, DateTime(2026, 12, 8, 7));
      expect(s.streak, 1); // Thứ Sáu 4/12 bị bỏ.
    });

    test('Thói quen tính phút: đạt khi đủ mục tiêu', () {
      final h = Habit(id: 2, name: 'Thiền', kind: HabitKind.minutes, target: 10, createdAt: DateTime(2026, 12, 1));
      expect(HabitStats.compute(h, {20261208: 7}, DateTime(2026, 12, 8, 21)).doneToday, isFalse);
      expect(HabitStats.compute(h, {20261208: 12}, DateTime(2026, 12, 8, 21)).doneToday, isTrue);
    });

    test('Nhắc: lặp hằng tuần theo từng thứ, đúng lịch, bỏ hôm nay khi đã làm, không nhắc khi tạm dừng', () {
      final h = habit.copyWith(reminderMinute: 20 * 60);
      final now = DateTime(2026, 12, 8, 9);
      final weekly = habitWeeklyReminders(h, now, doneToday: false);
      expect(weekly.map((e) => e.$1).toSet(), {1, 2, 3, 4, 5}); // Một lời nhắc lặp cho mỗi thứ.
      expect(weekly.first.$2, DateTime(2026, 12, 8, 20));
      // Đã làm hôm nay: lời nhắc thứ Ba bắt đầu từ tuần sau, các thứ khác giữ nguyên.
      final done = habitWeeklyReminders(h, now, doneToday: true);
      expect(done.firstWhere((e) => e.$1 == 2).$2, DateTime(2026, 12, 15, 20));
      expect(done.length, 5);
      // Đã qua giờ nhắc hôm nay cũng chuyển sang tuần sau.
      expect(habitWeeklyReminders(h, DateTime(2026, 12, 8, 21), doneToday: false).firstWhere((e) => e.$1 == 2).$2,
          DateTime(2026, 12, 15, 20));
      final times = habitReminderTimes(h, now, doneToday: false);
      expect(times.length, 10); // 14 ngày tới, chỉ T2–T6.
      expect(times.first, DateTime(2026, 12, 8, 20));
      expect(times.every((t) => t.weekday <= 5), isTrue);
      expect(habitReminderTimes(h, now, doneToday: true).first, DateTime(2026, 12, 9, 20));
      expect(habitReminderTimes(h.copyWith(paused: true), now, doneToday: false), isEmpty);
    });

    test('Ghi, sửa ngày cũ, xoá ghi nhầm; xoá thói quen xoá luôn lịch sử', () async {
      // Giờ thật (plugin từ chối đặt nhắc vào quá khứ): nhắc lúc 23:59 các ngày tới.
      final real = DateTime.now();
      final state = stateAt(DateTime(real.year, real.month, real.day, 0, 1));
      await state.load();
      final h = await state.saveHabit(Habit(name: 'Uống nước', target: 8, reminderMinute: 23 * 60 + 59, createdAt: DateTime(2026, 12, 1)));
      expect(calls, contains('zonedSchedule:${habitNotificationId(h.id!, 0)}'));
      await state.logHabit(h);
      await state.logHabit(h);
      expect(state.statsOf(h).today, 2);
      final yesterday = DateTime(real.year, real.month, real.day - 1);
      await state.setHabitValue(h, yesterday, 8);
      expect(state.logsOf(h)[dayKey(yesterday)], 8);
      await state.setHabitValue(h, yesterday, 0);
      expect(state.logsOf(h).containsKey(dayKey(yesterday)), isFalse);
      await state.deleteHabit(h);
      expect(state.habits, isEmpty);
      expect(await db.getHabitLogs(), isEmpty);
    });
  });

  group('Tập trung', () {
    test('Tính thời gian từ mốc đã lưu: tạm dừng, tiếp tục, khoá máy', () {
      final t0 = DateTime(2026, 12, 8, 9);
      var f = FocusTimer.start(t0, plannedSec: 25 * 60);
      expect(f.remainingSec(t0.add(const Duration(minutes: 10))), 15 * 60);
      f = f.pause(t0.add(const Duration(minutes: 10)));
      expect(f.remainingSec(t0.add(const Duration(hours: 3))), 15 * 60, reason: 'tạm dừng thì không trôi');
      f = f.resume(t0.add(const Duration(minutes: 30)));
      expect(f.endsAt(), t0.add(const Duration(minutes: 45)));
      final restored = FocusTimer.tryParse(f.toJson())!;
      expect(restored.remainingSec(t0.add(const Duration(minutes: 40))), 5 * 60);
      expect(restored.finished(t0.add(const Duration(minutes: 50))), isTrue);
      expect(restored.elapsedSec(t0.add(const Duration(minutes: 20))), 10 * 60, reason: 'đồng hồ lùi không trừ');
      expect(FocusTimer.tryParse('{hỏng'), isNull);
    });

    test('Kết thúc sớm ghi thời gian thực tế; không tự đánh dấu việc xong', () async {
      var now = DateTime.now();
      final t = await db.insertTask(Task(title: 'Viết báo cáo', createdAt: created));
      final state = AppState()..clock = () => now;
      await state.load();
      expect(await state.startFocus(taskId: t.id, minutes: 25), isTrue);
      expect(calls, contains('zonedSchedule:$focusNotificationId'));
      now = now.add(const Duration(minutes: 12));
      final s = (await state.finishFocus())!;
      expect(s.actualSec, 12 * 60);
      expect(s.completed, isFalse);
      expect(calls, contains('cancel:$focusNotificationId'));
      expect(state.focusMinutesForTask(t.id!), 12);
      expect((await db.getTask(t.id!))!.done, isFalse);
    });

    test('Mở lại app sau khi hết giờ: phiên được ghi đủ thời lượng, không tính thời gian thừa', () async {
      var now = DateTime(2026, 12, 8, 9);
      final first = AppState()..clock = () => now;
      await first.load();
      await first.startFocus(minutes: 25);

      now = now.add(const Duration(minutes: 5));
      final reopened = AppState()..clock = () => now;
      await reopened.load();
      expect(reopened.focus, isNotNull, reason: 'khôi phục phiên đang chạy');
      expect(reopened.focus!.remainingSec(now), 20 * 60);

      now = now.add(const Duration(hours: 2));
      final later = AppState()..clock = () => now;
      await later.refresh();
      expect(later.focus, isNull);
      final s = later.focusSessions.single;
      expect(s.actualSec, 25 * 60);
      expect(s.completed, isTrue);
      expect(s.endedAt, DateTime(2026, 12, 8, 9, 25));
    });
  });

  group('Sao lưu bản 5', () {
    test('Sao lưu rồi khôi phục giữ thói quen, lịch sử, phiên tập trung, mẫu, khối giờ, màu ghi chú', () async {
      final h = await db.saveHabit(Habit(name: 'Chạy', kind: HabitKind.minutes, target: 20, createdAt: created));
      await db.setHabitValue(h.id!, 20261207, 25);
      await db.insertFocusSession(FocusSession(
          plannedSec: 1500, actualSec: 1200, startedAt: DateTime(2026, 12, 7, 9), endedAt: DateTime(2026, 12, 7, 9, 20), completed: false));
      await db.insertTemplate(const TaskTemplate(name: 'Báo cáo tuần', title: 'Báo cáo tuần', checklist: ['Số liệu', 'Gửi sếp']));
      await db.insertTask(Task(title: 'Học', dueAt: DateTime(2026, 12, 9, 10), durationMin: 90, createdAt: created));
      await db.insertNote(Note(title: 'Màu', color: 3, notebook: 'Học tập', updatedAt: created));
      final backup = jsonDecode(jsonEncode(await db.exportAll())) as Map<String, dynamic>;
      final summary = validateBackup(backup, currentVersion: AppDatabase.version);
      expect([summary.habits, summary.habitLogs, summary.focusSessions, summary.templates], [1, 1, 1, 1]);

      await db.deleteHabit(h.id!);
      final state = stateAt(DateTime(2026, 12, 8));
      final r = await state.restore(backup);
      expect(r.habits, 1);
      expect(state.logsOf(state.habits.single)[20261207], 25);
      expect(state.focusSessions.length, 1);
      expect(state.userTemplates.single.checklist, ['Số liệu', 'Gửi sếp']);
      expect(state.tasks.single.durationMin, 90);
      expect(state.notes.single.color, 3);
      expect(state.notes.single.notebook, 'Học tập');
    });

    test('Từ chối lịch sử thói quen trỏ tới thói quen không có trong file', () async {
      final backup = jsonDecode(jsonEncode(await db.exportAll())) as Map<String, dynamic>;
      backup['habit_logs'] = [
        {'id': 1, 'habit_id': 99, 'day': 20261207, 'value': 1}
      ];
      expect(() => validateBackup(backup, currentVersion: AppDatabase.version), throwsA(isA<BackupFormatException>()));
    });
  });

  group('Mẫu việc', () {
    test('Có sẵn 4 mẫu (học tập, thanh toán, đi chợ, tập luyện) và lưu được mẫu riêng', () async {
      final state = stateAt(DateTime(2026, 12, 8));
      await state.load();
      expect(state.templates.map((t) => t.name), containsAll(['Học tập', 'Thanh toán', 'Đi chợ', 'Tập luyện']));
      await state.saveTemplate(const TaskTemplate(name: 'Mẫu riêng', title: 'x'));
      expect(state.templates.length, 5);
      await state.deleteTemplate(state.userTemplates.single);
      expect(state.templates.length, 4);
    });
  });
}
