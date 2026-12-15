import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Kiểm thử với SQLite thật (chạy trên máy tính qua sqflite_common_ffi).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  final db = AppDatabase.instance;

  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('reminder_test');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<Task> addRepeating(DateTime due, Repeat repeat) => db.insertTask(Task(
        title: 'Uống thuốc',
        dueAt: due,
        rule: RepeatRule(kind: repeat),
        repeatAnchor: due,
        createdAt: DateTime(2026, 1, 1),
      ));

  Future<int> countTasks() async => (await db.getTasks()).length;

  group('Chống tạo trùng lần lặp', () {
    test('Đánh dấu xong 2 lần liên tiếp chỉ tạo 1 lần kế tiếp', () async {
      final t = await addRepeating(DateTime(2026, 3, 10, 8), Repeat.daily);
      final now = DateTime(2026, 3, 10, 9);
      final first = await db.completeTask(t.id!, now);
      final second = await db.completeTask(t.id!, now);
      expect(first.created, isNotNull);
      expect(second.alreadyDone, isTrue);
      expect(second.created, isNull);
      expect(await countTasks(), 2);
    });

    test('Bấm xong nhiều lần cùng lúc chỉ tạo 1 lần kế tiếp', () async {
      final t = await addRepeating(DateTime(2026, 3, 10, 8), Repeat.daily);
      final now = DateTime(2026, 3, 10, 9);
      final results = await Future.wait([for (var i = 0; i < 5; i++) db.completeTask(t.id!, now)]);
      expect(results.where((r) => r.created != null).length, 1);
      expect(await countTasks(), 2);
    });

    test('Xong → bỏ xong → xong lại không tạo thêm lần kế tiếp', () async {
      final t = await addRepeating(DateTime(2026, 3, 10, 8), Repeat.weekly);
      final now = DateTime(2026, 3, 10, 9);
      final first = await db.completeTask(t.id!, now);
      await db.reopenTask(t.id!);
      final again = await db.completeTask(t.id!, now);
      expect(again.created, isNull);
      expect(again.task!.nextId, first.created!.id);
      expect(await countTasks(), 2);
    });

    test('Nếu lần kế tiếp đã bị xoá thì xong lại sẽ tạo lại đúng 1 lần', () async {
      final t = await addRepeating(DateTime(2026, 3, 10, 8), Repeat.daily);
      final now = DateTime(2026, 3, 10, 9);
      final first = await db.completeTask(t.id!, now);
      await db.deleteTask(first.created!.id!);
      await db.reopenTask(t.id!);
      final again = await db.completeTask(t.id!, now);
      expect(again.created, isNotNull);
      expect(await countTasks(), 2);
    });

    test('AppState bỏ qua thao tác bấm lặp trong lúc đang xử lý', () async {
      final t = await addRepeating(DateTime(2026, 3, 10, 8), Repeat.daily);
      final state = AppState();
      await state.load();
      final task = state.tasks.single;
      expect(task.id, t.id);
      await Future.wait([state.complete(task), state.complete(task), state.complete(task)]);
      expect(state.tasks.length, 2);
      expect(state.tasks.where((x) => !x.done).length, 1);
    });
  });

  group('Lịch lặp qua cơ sở dữ liệu', () {
    test('Chuỗi hằng tháng 31/01 → 28/02 → 31/03', () async {
      final jan = await addRepeating(DateTime(2026, 1, 31, 9), Repeat.monthly);
      final feb = (await db.completeTask(jan.id!, DateTime(2026, 1, 31, 10))).created!;
      expect(feb.dueAt, DateTime(2026, 2, 28, 9));
      final mar = (await db.completeTask(feb.id!, DateTime(2026, 2, 28, 10))).created!;
      expect(mar.dueAt, DateTime(2026, 3, 31, 9));
    });

    test('Hoàn thành việc quá hạn nhiều chu kỳ: lần kế tiếp ở tương lai', () async {
      final t = await addRepeating(DateTime(2026, 3, 1, 8), Repeat.daily);
      final now = DateTime(2026, 3, 20, 12);
      final next = (await db.completeTask(t.id!, now)).created!;
      expect(next.dueAt!.isAfter(now), isTrue);
      expect(next.dueAt, DateTime(2026, 3, 21, 8));
    });

    test('Lần kế tiếp mang theo checklist chưa tích', () async {
      final t = await addRepeating(DateTime(2026, 3, 10, 8), Repeat.daily);
      await db.replaceSubtasks(t.id!, const [Subtask(title: 'A', done: true), Subtask(title: 'B')]);
      final next = (await db.completeTask(t.id!, DateTime(2026, 3, 10, 9))).created!;
      final subs = (await db.getAllSubtasks())[next.id]!;
      expect(subs.map((s) => s.title), ['A', 'B']);
      expect(subs.every((s) => !s.done), isTrue);
    });
  });

  group('Hoãn thông báo', () {
    test('Thời điểm hoãn được lưu và bị xoá khi đánh dấu xong', () async {
      final t = await db.insertTask(Task(title: 'x', dueAt: DateTime(2030, 1, 1, 8), createdAt: DateTime(2026)));
      await db.snoozeTask(t.id!, DateTime(2030, 1, 1, 8, 10));
      expect((await db.getTask(t.id!))!.snoozedUntil, DateTime(2030, 1, 1, 8, 10));
      await db.completeTask(t.id!, DateTime(2030, 1, 1, 8, 5));
      expect((await db.getTask(t.id!))!.snoozedUntil, isNull);
    });

    test('Sao lưu rồi khôi phục giữ nguyên thời điểm hoãn và mốc lịch lặp', () async {
      final t = await db.insertTask(Task(
        title: 'x',
        dueAt: DateTime(2030, 2, 28, 8),
        rule: const RepeatRule(kind: Repeat.monthly),
        repeatAnchor: DateTime(2030, 1, 31, 8),
        createdAt: DateTime(2026),
      ));
      await db.snoozeTask(t.id!, DateTime(2030, 2, 28, 9));
      final backup = await db.exportAll();
      await db.deleteTask(t.id!);
      await db.importAll(backup);
      final back = (await db.getTask(t.id!))!;
      expect(back.snoozedUntil, DateTime(2030, 2, 28, 9));
      expect(back.repeatAnchor, DateTime(2030, 1, 31, 8));
    });

    test('Khôi phục file sao lưu cũ (chưa có cột hoãn) vẫn chạy', () async {
      await db.importAll({
        'app': 'ReminderT',
        'version': 2,
        'tasks': [
          {
            'id': 1, 'title': 'cũ', 'description': '', 'due_at': DateTime(2030, 1, 31).millisecondsSinceEpoch,
            'priority': 1, 'repeat_rule': 3, 'done': 0, 'tag': '', 'note_id': null,
            'remind_before': 0, 'completed_at': null, 'created_at': DateTime(2026).millisecondsSinceEpoch,
          },
        ],
        'subtasks': [], 'notes': [], 'tags': [],
      });
      final t = (await db.getTask(1))!;
      expect(t.snoozedUntil, isNull);
      expect(t.repeatAnchor, DateTime(2030, 1, 31)); // Mốc lấy từ hạn chót.
    });

    test('Từ chối file sao lưu của phiên bản mới hơn, dữ liệu giữ nguyên', () async {
      await db.insertTask(Task(title: 'giữ lại', createdAt: DateTime(2026)));
      await expectLater(
        db.importAll({'app': 'ReminderT', 'version': 99, 'tasks': []}),
        throwsA(isA<BackupFormatException>()),
      );
      expect(await countTasks(), 1);
    });
  });

  test('Nâng cấp từ cơ sở dữ liệu phiên bản 2 không mất dữ liệu', () async {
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
            await d.execute('CREATE TABLE tags (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, color INTEGER NOT NULL)');
          },
        ));
    final due = DateTime(2026, 1, 31, 9).millisecondsSinceEpoch;
    await old.insert('tasks', {'title': 'Tiền nhà', 'due_at': due, 'repeat_rule': 3, 'created_at': 0, 'tag': 'Nhà'});
    await old.insert('notes', {'title': 'Ghi chú cũ', 'updated_at': 0});
    await old.insert('tags', {'name': 'Nhà', 'color': 0xFF2457C5});
    await old.close();

    final tasks = await db.getTasks();
    expect(tasks.single.title, 'Tiền nhà');
    expect(tasks.single.repeatAnchor, DateTime(2026, 1, 31, 9));
    expect((await db.getNotes()).single.title, 'Ghi chú cũ');
    expect((await db.getTags()).single.name, 'Nhà');
    await db.setSetting('theme', 'dark');
    expect(await db.getSetting('theme'), 'dark');
  });

  test('5.1: nâng cấp từ cơ sở dữ liệu phiên bản 1 lên 8 không mất dữ liệu', () async {
    final path = AppDatabase.pathOverride!;
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, v) async {
            await d.execute('''CREATE TABLE tasks (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
              description TEXT NOT NULL DEFAULT '', due_at INTEGER, priority INTEGER NOT NULL DEFAULT 1,
              repeat_rule INTEGER NOT NULL DEFAULT 0, done INTEGER NOT NULL DEFAULT 0, tag TEXT NOT NULL DEFAULT '',
              note_id INTEGER, created_at INTEGER NOT NULL)''');
            await d.execute('''CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
              content TEXT NOT NULL DEFAULT '', tag TEXT NOT NULL DEFAULT '', pinned INTEGER NOT NULL DEFAULT 0,
              updated_at INTEGER NOT NULL)''');
          },
        ));
    await old.insert('tasks', {'title': 'Việc từ bản 1', 'due_at': DateTime(2026, 3, 1, 8).millisecondsSinceEpoch, 'created_at': 0, 'tag': 'Cũ', 'done': 1});
    await old.insert('tasks', {'title': 'Việc chưa xong', 'created_at': 0, 'priority': 2});
    await old.insert('notes', {'title': 'Ghi chú bản 1', 'content': 'nội dung', 'tag': 'Cũ', 'pinned': 1, 'updated_at': 0});
    await old.close();

    final tasks = await db.getTasks();
    expect(tasks.map((t) => t.title).toSet(), {'Việc từ bản 1', 'Việc chưa xong'});
    expect(tasks.firstWhere((t) => t.title == 'Việc từ bản 1').done, isTrue);
    final note = (await db.getNotes()).single;
    expect((note.title, note.content, note.pinned), ('Ghi chú bản 1', 'nội dung', true));
    expect((await db.getTags()).single.name, 'Cũ');
    final d = await db.db;
    expect(await d.getVersion(), AppDatabase.version);
  });
}
