import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/planner_extra.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:app_remind/screens/share_intake.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' show AndroidFlutterLocalNotificationsPlugin;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Kiểm thử bản 6: độ tin cậy, danh sách, nhiều mốc nhắc, kế hoạch tuần,
/// tổng kết ngày, khu vườn, widget và chia sẻ.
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
    dir = await Directory.systemTemp.createTemp('reminder_v6');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  group('Thống kê thói quen', () {
    final h = Habit(id: 1, name: 'Chạy', daysMask: 0x01 | 0x04, createdAt: DateTime(2026, 11, 1)); // T2, T4.

    test('Ngày làm thêm tính riêng, không có tỷ lệ kiểu 3/2', () {
      // Tuần 7–13/12/2026: làm T2 (theo lịch), T3 và CN… hôm nay là T3 9/12? 8/12 là thứ Ba.
      final logs = {20261207: 1, 20261208: 1};
      final s = HabitStats.compute(h, logs, DateTime(2026, 12, 8, 20));
      expect(s.weekPlanned, 2);
      expect(s.weekDone, 1);
      expect(s.weekExtra, 1);
      expect(s.weekDone <= s.weekPlanned, isTrue);
      expect(s.weekLabel, '1/2 ngày theo lịch · 1 ngày làm thêm');
    });

    test('Chuỗi chỉ đếm ngày theo lịch; hôm nay là ngày nghỉ không làm đứt chuỗi', () {
      final logs = {20261130: 1, 20261202: 1, 20261207: 1};
      final s = HabitStats.compute(h, logs, DateTime(2026, 12, 8, 9)); // Thứ Ba: ngày nghỉ.
      expect(s.scheduledToday, isFalse);
      expect(s.streak, 3);
      final withExtra = HabitStats.compute(h, {...logs, 20261208: 1}, DateTime(2026, 12, 8, 21));
      expect(withExtra.streak, 3, reason: 'làm thêm không cộng vào chuỗi');
      expect(withExtra.weekExtra, 1);
    });

    test('Tỷ lệ 30 ngày chỉ tính ngày theo lịch kể từ lúc tạo', () {
      final fresh = Habit(id: 2, name: 'Mới', createdAt: DateTime(2026, 12, 6)); // Mỗi ngày.
      final s = HabitStats.compute(fresh, {20261206: 1, 20261207: 1}, DateTime(2026, 12, 8, 9));
      expect(s.monthPlanned, 3);
      expect(s.monthDone, 2);
    });
  });

  group('Nơi mở khi chạm thông báo', () {
    test('Đọc đúng việc, thói quen, tập trung', () {
      expect(OpenTarget.parse('task:12'), isA<OpenTask>().having((t) => t.id, 'id', 12));
      expect(OpenTarget.parse('7'), isA<OpenTask>().having((t) => t.id, 'id', 7), reason: 'thông báo cũ');
      expect(OpenTarget.parse('habit:3'), isA<OpenHabit>().having((t) => t.log, 'log', isFalse));
      expect(OpenTarget.parse('habitlog:3'), isA<OpenHabit>().having((t) => t.log, 'log', isTrue));
      expect(OpenTarget.parse('focus'), isA<OpenFocus>());
      expect(OpenTarget.parse('quickadd'), isA<OpenQuickAdd>());
      expect(OpenTarget.parse('habit:x'), isNull);
      expect(OpenTarget.parse(''), isNull);
    });
  });

  group('Tách ẩn mô-đun và tắt lời nhắc', () {
    test('Ẩn Thói quen không tắt lời nhắc thói quen; tắt nhắc thì huỷ lời nhắc', () async {
      final now = DateTime.now();
      final h = await db.saveHabit(Habit(name: 'Đọc', reminderMinute: 23 * 60 + 59, createdAt: created));
      final state = AppState()..clock = () => now;
      await state.load();
      await state.setShowHabits(false);
      calls.clear();
      await state.scheduleHabits();
      expect(calls.where((c) => c.startsWith('zonedSchedule:')).length, 7, reason: 'vẫn đặt 7 lời nhắc lặp hằng tuần');
      expect(state.habitReminders, isTrue);
      calls.clear();
      await state.setHabitReminders(false);
      expect(calls.where((c) => c.startsWith('zonedSchedule:')), isEmpty);
      expect(calls, contains('cancel:${habitNotificationId(h.id!, 0)}'));
      final reopened = AppState()..clock = () => now;
      await reopened.load();
      expect(reopened.showHabits, isFalse);
      expect(reopened.habitReminders, isFalse);
    });

    test('Tắt báo hết giờ tập trung: đồng hồ vẫn chạy, không đặt thông báo', () async {
      final state = AppState()..clock = DateTime.now;
      await state.load();
      await state.setFocusAlerts(false);
      calls.clear();
      expect(await state.startFocus(minutes: 10), isTrue);
      expect(state.focus, isNotNull);
      expect(calls.where((c) => c == 'zonedSchedule:$focusNotificationId'), isEmpty);
    });
  });

  group('Lưu phiên tập trung', () {
    test('Lưu lỗi: giữ phiên, báo lỗi, không bắt đầu phiên mới; thử lại thì lưu đúng một lần', () async {
      var now = DateTime(2026, 12, 8, 9);
      final state = AppState()..clock = () => now;
      await state.load();
      await state.startFocus(minutes: 25);
      now = now.add(const Duration(minutes: 20));
      // Giả lập lỗi bộ nhớ: bảng lịch sử tạm thời không ghi được.
      final raw = await db.db;
      await raw.execute('ALTER TABLE focus_sessions RENAME TO focus_sessions_tmp');
      expect(await state.finishFocus(), isNull);
      expect(state.focusError, isNotNull);
      expect(state.focus, isNotNull, reason: 'phiên được giữ để thử lại');
      expect(state.focus!.running, isFalse, reason: 'dừng đồng hồ ở thời gian thực tế');
      await expectLater(state.startFocus(minutes: 5), throwsA(isA<FocusSaveException>()));

      await raw.execute('ALTER TABLE focus_sessions_tmp RENAME TO focus_sessions');
      // Sau khi tắt / mở lại app, phiên vẫn còn, đúng 20 phút đã chạy.
      now = now.add(const Duration(minutes: 30));
      final reopened = AppState()..clock = () => now;
      await reopened.load();
      expect(reopened.focus, isNotNull);
      expect(reopened.focus!.elapsedSec(now), 20 * 60);

      expect(await state.retryFocusSave(), isTrue);
      expect(state.focusError, isNull);
      expect(state.focus, isNull);
      expect(state.focusSessions.single.actualSec, 20 * 60);
      // Thiết bị khác (hoặc lần mở app sau) ghi lại cùng phiên: không tạo trùng.
      await reopened.finishFocus();
      expect((await db.getFocusSessions()).length, 1);
    });
  });
  group('Nhiều mốc nhắc cho một việc', () {
    test('Chuẩn hoá: tối đa 3 mốc thêm, không trùng, không trùng mốc chính, giảm dần', () {
      expect(normalizeReminders([30, 1440, 30, 0, 60, 5, -3, 99999], primary: 0), [1440, 60, 30]);
      expect(parseReminderList('1440, 30,abc,30', primary: 30), [1440]);
      expect(parseReminderList('', primary: 0), isEmpty);
    });

    test('Mốc đã qua và mốc trước khi hết hoãn bị bỏ qua', () {
      final due = DateTime(2026, 12, 10, 9);
      final t = Task(title: 'Thi', dueAt: due, extraReminders: const [1440, 60], createdAt: created);
      final early = t.extraNotifyTimes(DateTime(2026, 12, 8, 9));
      expect(early.map((e) => e.$2), [DateTime(2026, 12, 9, 9), DateTime(2026, 12, 10, 8)]);
      expect(t.extraNotifyTimes(DateTime(2026, 12, 9, 12)).map((e) => e.$1), [1], reason: 'mốc 1 ngày trước đã qua');
      final snoozed = t.copyWith(snoozedUntil: DateTime(2026, 12, 10, 8, 30));
      expect(snoozed.extraNotifyTimes(DateTime(2026, 12, 9, 12)), isEmpty, reason: 'đang hoãn tới sau mốc 60 phút');
      expect(t.copyWith(done: true).extraNotifyTimes(DateTime(2026, 12, 8)), isEmpty);
    });

    test('Lưu việc đặt đủ các mốc; xoá huỷ tất cả; việc lặp mang mốc sang lần sau', () async {
      final now = DateTime.now();
      final due = DateTime(now.year, now.month, now.day + 3, 9);
      final state = AppState()..clock = () => now;
      await state.load();
      calls.clear();
      final (t, _) = await state.saveTask(Task(
          title: 'Họp', dueAt: due, rule: const RepeatRule(kind: Repeat.daily), extraReminders: const [1440, 30],
          createdAt: created));
      final id = t.id!;
      expect(calls, containsAll(['zonedSchedule:$id', 'zonedSchedule:${extraNotificationId(id, 0)}', 'zonedSchedule:${extraNotificationId(id, 1)}']));
      expect(calls.toSet().length, calls.length, reason: 'không đặt trùng');

      final out = await state.complete(state.taskById(id)!);
      final next = state.tasks.firstWhere((x) => !x.done && x.id != id);
      expect(out, isNotNull);
      expect(next.extraReminders, [1440, 30]);

      calls.clear();
      await state.deleteTask(next);
      for (final slot in [0, 1, 2]) {
        expect(calls, contains('cancel:${extraNotificationId(next.id!, slot)}'));
      }
    });
  });

  group('Danh sách / dự án', () {
    test('Xoá danh sách giữ việc, chuyển về Hộp thư chung; lưu trữ và tiến độ', () async {
      final state = AppState()..clock = () => DateTime(2026, 12, 8, 9);
      await state.load();
      final l = await state.saveList(TaskList(name: 'Học tập', icon: 'school', color: 0xFF7C6FE6, createdAt: created));
      final a = await db.insertTask(Task(title: 'Ôn bài', listId: l.id, createdAt: created));
      await db.insertTask(Task(title: 'Làm bài tập', listId: l.id, done: true, completedAt: created, createdAt: created));
      await state.load();
      expect(state.listProgress(l.id!), (done: 1, total: 2));
      await state.setListArchived(state.listById(l.id!)!, true);
      expect(state.activeLists, isEmpty);
      expect(state.archivedLists.single.name, 'Học tập');
      await state.deleteList(state.listById(l.id!)!);
      expect(state.lists, isEmpty);
      expect(state.taskById(a.id!)!.listId, isNull);
      expect(state.tasks.length, 2);
    });
  });

  group('Kế hoạch tuần', () {
    test('Cảnh báo ngày quá tải và xếp việc vào ngày giữ giờ cũ', () async {
      final now = DateTime(2026, 12, 7, 8); // Thứ Hai.
      final state = AppState()..clock = () => now;
      await state.load();
      for (var i = 0; i < 3; i++) {
        await db.insertTask(Task(title: 'Khối $i', dueAt: DateTime(2026, 12, 9, 10 + 3 * i), durationMin: 180, createdAt: created));
      }
      final free = await db.insertTask(Task(title: 'Viết báo cáo', dueAt: DateTime(2026, 12, 7, 15, 30), createdAt: created));
      await state.load();
      final loads = state.weekLoads(now);
      expect(loads.length, 7);
      expect(loads[2].minutes, 540);
      expect(loads[2].overloaded, isTrue);
      expect(loads[0].overloaded, isFalse);

      await state.setWeekImportant(state.taskById(free.id!)!, true);
      expect(state.weekImportant(now).single.id, free.id);
      await state.assignDay(state.taskById(free.id!)!, DateTime(2026, 12, 11));
      await state.load();
      expect(state.taskById(free.id!)!.dueAt, DateTime(2026, 12, 11, 15, 30));
    });
  });

  group('Tổng kết ngày', () {
    test('Chọn lại ba việc quan trọng thay thế lựa chọn cũ; không tự dời việc', () async {
      final now = DateTime(2026, 12, 8, 21);
      final state = AppState()..clock = () => now;
      await state.load();
      final ids = [
        for (var i = 0; i < 4; i++)
          (await db.insertTask(Task(title: 'Việc $i', dueAt: DateTime(2026, 12, 8, 10 + i), createdAt: created))).id!,
      ];
      await state.load();
      await state.saveReview(now, note: '  Ngày ổn  ', topIds: ids.take(3).toList());
      final tomorrow = DateTime(2026, 12, 9);
      expect(state.topTasksOn(tomorrow).map((t) => t.id), ids.take(3));
      expect(state.reviewOf(now)!.note, 'Ngày ổn');
      await state.saveReview(now, topIds: [ids[3]]);
      expect(state.topTasksOn(tomorrow).map((t) => t.id), [ids[3]]);
      expect(state.reviews.length, 1, reason: 'mỗi ngày một bản tổng kết');
      expect(state.leftOn(now).length, 4, reason: 'tổng kết không tự dời việc');
      expect(state.taskById(ids[0])!.dueAt, DateTime(2026, 12, 8, 10));
    });
  });

  group('Khu vườn tập trung', () {
    test('Phút thừa sang cây mới, cây không bao giờ chết', () {
      final now = DateTime(2026, 12, 8);
      var g = growGarden(const [], 100, kind: 'mam', now: now);
      expect(g.single.grownMin, 100);
      expect(plantStage(g.single.grownMin, g.single.goalMin), lessThan(4));
      g = growGarden(g, 200, kind: 'hoa', now: now);
      expect(g.length, 3);
      expect(g[0].grown, isTrue);
      expect(g[1].grown, isTrue);
      expect(g[2].grownMin, 300 - 2 * plantGoalMinutes);
      expect(g.where((p) => p.grown).length, 2);
    });

    test('Kết thúc phiên lưu cây và có trong bản sao lưu', () async {
      var now = DateTime(2026, 12, 8, 9);
      final state = AppState()..clock = () => now;
      await state.load();
      await state.setCompanionMode('garden'); // Bản 7: người dùng mới chọn trồng cây.
      await state.startFocus(minutes: 25);
      now = now.add(const Duration(minutes: 25));
      expect(await state.finishFocus(), isNotNull);
      expect(state.garden.single.grownMin, 25);
      final backup = await db.exportAll(now: now);
      final summary = validateBackup(jsonDecode(jsonEncode(backup)), currentVersion: AppDatabase.version);
      expect(summary.plants, 1);
    });
  });

  group('Sao lưu và nâng cấp', () {
    test('Sao lưu rồi khôi phục giữ danh sách, sổ, tổng kết, khu vườn và mốc nhắc', () async {
      final now = DateTime(2026, 12, 8, 9);
      final l = await db.saveList(TaskList(name: 'Nhà', icon: 'home', color: 0xFF4FB59A, createdAt: created));
      await db.insertTask(Task(title: 'Dọn nhà', listId: l.id, dueAt: DateTime(2026, 12, 9), extraReminders: const [60], createdAt: created));
      await db.saveNotebookMeta(const NotebookMeta(name: 'Ý tưởng', icon: 'idea', cover: 2));
      await db.saveReview(DayReview(day: 20261207, note: 'Vui', doneCount: 2, createdAt: now));
      await db.finishFocusSession(
          FocusSession(startedAt: now, endedAt: now.add(const Duration(minutes: 25)), plannedSec: 1500, actualSec: 1500, completed: true), gardenKind: 'mam', now: now);
      final data = jsonDecode(jsonEncode(await db.exportAll(now: now))) as Map<String, dynamic>;
      final summary = validateBackup(data, currentVersion: AppDatabase.version);
      expect(summary.lists, 1);
      expect(summary.reviews, 1);

      await db.close();
      AppDatabase.pathOverride = '${dir.path}/restored.db';
      await db.importAll(data);
      expect((await db.getLists()).single.name, 'Nhà');
      final t = (await db.getTasks()).single;
      expect(t.listId, isNotNull);
      expect(t.extraReminders, [60]);
      expect((await db.getNotebookMeta()).single.cover, 2);
      expect((await db.getReviews()).single.note, 'Vui');
      expect((await db.getGarden()).single.grownMin, 25);
    });

    test('Dữ liệu cũ (bản 2) mở được: việc chưa có danh sách, không có mốc nhắc thêm', () async {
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
      await old.insert('tasks', {'title': 'Việc cũ', 'remind_before': 30, 'created_at': 0});
      await old.close();
      final t = (await db.getTasks()).single;
      expect(t.listId, isNull);
      expect(t.extraReminders, isEmpty);
      expect(t.weekKey, isNull);
      expect(await db.getLists(), isEmpty);
      expect(await db.getGarden(), isEmpty);
    });
  });

  group('Widget và chia sẻ', () {
    test('Chế độ riêng tư không gửi tên việc / thói quen lên widget', () async {
      final now = DateTime(2026, 12, 8, 9);
      await db.insertTask(Task(title: 'Khám răng', dueAt: DateTime(2026, 12, 8, 15), createdAt: created));
      await db.saveHabit(Habit(name: 'Uống nước', createdAt: created));
      final state = AppState()..clock = () => now;
      await state.load();
      var p = widgetPayload(state);
      expect(p['day'], 20261208);
      expect((p['tasks'] as List).single['title'], 'Khám răng');
      expect((p['tasks'] as List).single['time'], '15:00');
      expect((p['habits'] as List).single['name'], 'Uống nước');
      await state.setWidgetPrivate(true);
      p = widgetPayload(state);
      expect(jsonEncode(p), isNot(contains('Khám răng')));
      expect(jsonEncode(p), isNot(contains('Uống nước')));
      expect(p['open_count'], 1);
    });

    test('Đọc nội dung mở từ widget / chia sẻ', () {
      expect(parseLaunch('share:  Mua sữa\nhttps://a.vn/x '), isA<OpenShared>().having((s) => s.text, 'text', 'Mua sữa\nhttps://a.vn/x'));
      expect(parseLaunch('share:   '), isNull);
      expect(parseLaunch('habitlog:3'), isA<OpenHabit>().having((h) => h.log, 'log', isTrue));
      expect(parseLaunch('quickadd'), isA<OpenQuickAdd>());
      expect(parseLaunch(null), isNull);
      final one = splitShared('https://vnexpress.net/bai-viet');
      expect(one.title, 'Xem vnexpress.net');
      expect(one.links.single, 'https://vnexpress.net/bai-viet');
      final long = splitShared('${'a' * 100}\nnội dung');
      expect(long.title.length, 78);
      expect(long.body, contains('nội dung'));
    });
  });
}
