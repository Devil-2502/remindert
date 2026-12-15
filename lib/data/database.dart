import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'attachments.dart';
import 'context_triggers.dart';
import 'backup_format.dart';
import 'companion_db.dart';
import 'companion_models.dart';
import 'models.dart';
import 'planner_extra.dart';
import 'planner_models.dart';
import 'v8_db.dart';

/// Việc đã bị thay đổi ở nơi khác (ví dụ bấm "Xong" trên thông báo) kể từ khi
/// được mở để sửa. Không ghi đè; người dùng cần tải lại.
class ConflictException implements Exception {
  const ConflictException();
  @override
  String toString() => 'Việc này vừa được thay đổi ở nơi khác';
}

/// Lưu việc, việc con, nhãn, ghi chú và cài đặt vào SQLite trên điện thoại.
/// Không cần mạng.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const version = 8;
  Database? _db;

  /// Dùng trong kiểm thử: mở cơ sở dữ liệu ở đường dẫn khác.
  static String? pathOverride;

  Future<String> get _path async => pathOverride ?? p.join(await getDatabasesPath(), 'app_remind.db');

  Future<Database> get db async {
    return _db ??= await openDatabase(
      await _path,
      version: version,
      // 5.2: app, widget và nút trên thông báo có thể cùng ghi một lúc: chờ
      // tối đa 5 giây thay vì báo lỗi "database is locked" ngay.
      onConfigure: (db) async {
        try {
          await db.rawQuery('PRAGMA busy_timeout = 5000');
        } catch (_) {}
      },
      // 5.3: chỉ mục cho các truy vấn hay dùng nhất (danh sách việc, thống kê).
      // IF NOT EXISTS nên chạy mỗi lần mở cũng không tốn gì; không đổi phiên bản DB.
      onOpen: (db) async {
        try {
          await db.execute('CREATE INDEX IF NOT EXISTS idx_tasks_state ON tasks(deleted_at, done, due_at)');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_tasks_completed ON tasks(completed_at)');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_focus_started ON focus_sessions(started_at)');
        } catch (e) {
          debugPrint('Không tạo được chỉ mục: $e');
        }
        // 5.4: tệp đính kèm của việc. Thêm bảng, không đổi bảng cũ.
        await db.execute(createAttachmentsTable);
        await db.execute('CREATE INDEX IF NOT EXISTS idx_attach_task ON task_attachments(task_id)');
        // 5.4: nhắc theo ngữ cảnh (cắm sạc, nối Bluetooth).
        await db.execute(createContextsTable);
      },
      onCreate: (db, v) async {
        await db.execute('''
          CREATE TABLE tasks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            description TEXT NOT NULL DEFAULT '',
            due_at INTEGER,
            priority INTEGER NOT NULL DEFAULT 1,
            repeat_rule INTEGER NOT NULL DEFAULT 0,
            done INTEGER NOT NULL DEFAULT 0,
            tag TEXT NOT NULL DEFAULT '',
            note_id INTEGER,
            remind_before INTEGER NOT NULL DEFAULT 0,
            completed_at INTEGER,
            created_at INTEGER NOT NULL,
            repeat_anchor INTEGER,
            snoozed_until INTEGER,
            next_id INTEGER
          )''');
        await db.execute('''
          CREATE TABLE notes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            content TEXT NOT NULL DEFAULT '',
            tag TEXT NOT NULL DEFAULT '',
            pinned INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL
          )''');
        await _createV2Tables(db);
        await _createSettings(db);
        await _addV4Columns(db);
        await _addV5(db);
        await _addV6(db);
        await createCompanionTables(db);
        await createV8(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE tasks ADD COLUMN remind_before INTEGER NOT NULL DEFAULT 0');
          await db.execute('ALTER TABLE tasks ADD COLUMN completed_at INTEGER');
          await _createV2Tables(db);
          final rows = await db.rawQuery(
              "SELECT tag FROM tasks WHERE tag != '' UNION SELECT tag FROM notes WHERE tag != ''");
          var i = 0;
          for (final r in rows) {
            await db.insert('tags', {'name': r['tag'], 'color': tagPalette[i++ % tagPalette.length]},
                conflictAlgorithm: ConflictAlgorithm.ignore);
          }
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE tasks ADD COLUMN repeat_anchor INTEGER');
          await db.execute('ALTER TABLE tasks ADD COLUMN snoozed_until INTEGER');
          await db.execute('ALTER TABLE tasks ADD COLUMN next_id INTEGER');
          await db.execute(
              'UPDATE tasks SET repeat_anchor = due_at WHERE repeat_rule != 0 AND due_at IS NOT NULL');
          await _createSettings(db);
        }
        if (oldVersion < 4) {
          // Chỉ thêm cột; dữ liệu cũ giữ nguyên.
          await _addV4Columns(db);
        }
        if (oldVersion < 5) {
          // Thêm cột và bảng mới; dữ liệu cũ giữ nguyên.
          await _addV5(db);
        }
        if (oldVersion < 6) {
          // Danh sách, nhiều mốc nhắc, kế hoạch tuần, tổng kết ngày, khu vườn.
          await _addV6(db);
        }
        if (oldVersion < 7) {
          // Góc đồng hành: thú cưng, ví Hạt nắng, vật phẩm, giao dịch thưởng.
          // Chỉ thêm bảng; không thưởng hồi tố cho việc đã xong trước đó.
          await createCompanionTables(db);
        }
        if (oldVersion < 8) {
          // ReminderT 5.0: gấu trúc, ảnh ghi chú, ghi chú bí mật, việc phụ thuộc,
          // mẫu kế hoạch, đếm ngược, địa điểm, mã toàn cục cho đồng bộ.
          // Chỉ thêm bảng / cột; dữ liệu cũ (mèo, vườn, Hạt nắng, vật phẩm) giữ nguyên.
          await createV8(db);
        }
      },
    );
  }

  Future<void> _createV2Tables(Database db) async {
    await db.execute('''
      CREATE TABLE subtasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        done INTEGER NOT NULL DEFAULT 0,
        position INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        color INTEGER NOT NULL
      )''');
  }

  Future<void> _createSettings(Database db) async {
    await db.execute('CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
  }

  Future<void> _addV4Columns(Database db) async {
    for (final col in const [
      'repeat_interval INTEGER NOT NULL DEFAULT 1',
      'repeat_weekdays INTEGER NOT NULL DEFAULT 0',
      'repeat_until INTEGER',
      'repeat_count INTEGER',
      'occurrence_index INTEGER NOT NULL DEFAULT 0',
      'occurrence_at INTEGER',
      'skipped INTEGER NOT NULL DEFAULT 0',
      'missed_count INTEGER NOT NULL DEFAULT 0',
      'version INTEGER NOT NULL DEFAULT 0',
    ]) {
      await db.execute('ALTER TABLE tasks ADD COLUMN $col');
    }
    await db.execute('CREATE INDEX IF NOT EXISTS idx_subtasks_task ON subtasks(task_id)');
  }

  Future<void> _addV5(Database db) async {
    await db.execute('ALTER TABLE tasks ADD COLUMN duration_min INTEGER NOT NULL DEFAULT 0');
    await db.execute('ALTER TABLE tasks ADD COLUMN deleted_at INTEGER');
    await db.execute("ALTER TABLE notes ADD COLUMN color INTEGER NOT NULL DEFAULT 0");
    await db.execute("ALTER TABLE notes ADD COLUMN notebook TEXT NOT NULL DEFAULT ''");
    await db.execute('''
      CREATE TABLE templates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        priority INTEGER NOT NULL DEFAULT 1,
        tag TEXT NOT NULL DEFAULT '',
        remind_before INTEGER NOT NULL DEFAULT 0,
        duration_min INTEGER NOT NULL DEFAULT 0,
        checklist TEXT NOT NULL DEFAULT '[]',
        icon TEXT NOT NULL DEFAULT 'task'
      )''');
    await db.execute('''
      CREATE TABLE habits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon TEXT NOT NULL DEFAULT 'spa',
        color INTEGER NOT NULL,
        kind INTEGER NOT NULL DEFAULT 0,
        target INTEGER NOT NULL DEFAULT 1,
        days_mask INTEGER NOT NULL DEFAULT 127,
        reminder_minute INTEGER,
        paused INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE habit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        habit_id INTEGER NOT NULL,
        day INTEGER NOT NULL,
        value INTEGER NOT NULL,
        UNIQUE(habit_id, day)
      )''');
    await db.execute('''
      CREATE TABLE focus_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        is_break INTEGER NOT NULL DEFAULT 0,
        planned_sec INTEGER NOT NULL,
        actual_sec INTEGER NOT NULL,
        started_at INTEGER NOT NULL,
        ended_at INTEGER NOT NULL,
        completed INTEGER NOT NULL DEFAULT 0
      )''');
  }

  Future<void> _addV6(Database db) async {
    await db.execute('ALTER TABLE tasks ADD COLUMN list_id INTEGER');
    await db.execute("ALTER TABLE tasks ADD COLUMN reminders TEXT NOT NULL DEFAULT ''");
    await db.execute('ALTER TABLE tasks ADD COLUMN week_key INTEGER');
    await db.execute('ALTER TABLE tasks ADD COLUMN top_day INTEGER');
    await db.execute('''
      CREATE TABLE lists (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        icon TEXT NOT NULL DEFAULT 'list',
        color INTEGER NOT NULL,
        description TEXT NOT NULL DEFAULT '',
        archived INTEGER NOT NULL DEFAULT 0,
        position INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE notebooks (
        name TEXT PRIMARY KEY,
        icon TEXT NOT NULL DEFAULT 'book',
        cover INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE day_reviews (
        day INTEGER PRIMARY KEY,
        note TEXT NOT NULL DEFAULT '',
        done_count INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )''');
    await db.execute('''
      CREATE TABLE garden (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        grown_min INTEGER NOT NULL DEFAULT 0,
        goal_min INTEGER NOT NULL,
        planted_at INTEGER NOT NULL,
        completed_at INTEGER
      )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_tasks_list ON tasks(list_id)');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  // ---- Cài đặt ----

  Future<String?> getSetting(String key) async {
    final rows = await (await db).query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<Map<String, String>> getAllSettings() async {
    final rows = await (await db).query('settings');
    return {for (final r in rows) r['key'] as String: (r['value'] as String?) ?? ''};
  }

  Future<void> setSetting(String key, String value) async {
    await (await db).insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteSetting(String key) async {
    await (await db).delete('settings', where: 'key = ?', whereArgs: [key]);
  }

  // ---- Việc cần làm ----

  Future<List<Task>> getTasks() async {
    final rows = await (await db)
        .query('tasks', where: 'deleted_at IS NULL', orderBy: 'done, due_at IS NULL, due_at');
    return rows.map(Task.fromMap).toList();
  }

  /// Việc trong thùng rác, mới xoá trước.
  Future<List<Task>> getTrash() async {
    final rows = await (await db).query('tasks', where: 'deleted_at IS NOT NULL', orderBy: 'deleted_at DESC');
    return rows.map(Task.fromMap).toList();
  }

  /// Chuyển việc vào thùng rác (giữ nguyên dữ liệu và checklist).
  Future<void> trashTask(int id, DateTime now) async {
    await (await db).rawUpdate('UPDATE tasks SET deleted_at = ?, version = version + 1 WHERE id = ?',
        [now.millisecondsSinceEpoch, id]);
  }

  /// Lấy lại việc từ thùng rác.
  Future<Task?> untrashTask(int id) async {
    final d = await db;
    await d.rawUpdate('UPDATE tasks SET deleted_at = NULL, version = version + 1 WHERE id = ?', [id]);
    return getTask(id);
  }

  /// Xoá hẳn các việc đã ở thùng rác lâu hơn [days] ngày. Trả về số việc đã xoá.
  Future<int> purgeTrash(DateTime now, {int days = 30}) async {
    final limit = now.subtract(Duration(days: days)).millisecondsSinceEpoch;
    final d = await db;
    final ids = (await d.query('tasks', columns: ['id'], where: 'deleted_at IS NOT NULL AND deleted_at < ?', whereArgs: [limit]))
        .map((r) => r['id'] as int)
        .toList();
    for (final id in ids) {
      await deleteTask(id);
    }
    return ids.length;
  }

  Future<Task?> getTask(int id) async {
    final rows = await (await db).query('tasks', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Task.fromMap(rows.first);
  }

  /// Thêm việc mới. Nếu [t] đã có id (khi hoàn tác xoá) thì giữ nguyên id đó.
  Future<Task> insertTask(Task t) async {
    final map = t.toMap();
    if (t.id == null) map.remove('id');
    final id = await (await db).insert('tasks', map);
    return t.copyWith(id: id);
  }

  /// Ghi đè việc nếu chưa ai sửa nó kể từ khi đọc ([Task.version] khớp).
  /// Ném [ConflictException] nếu đã bị thay đổi. Trả về bản đã lưu.
  Future<Task> updateTask(Task t, {DatabaseExecutor? executor}) async {
    final e = executor ?? await db;
    final saved = t.copyWith(version: t.version + 1);
    final n = await e.update('tasks', saved.toMap(),
        where: 'id = ? AND version = ?', whereArgs: [t.id, t.version]);
    if (n == 0) throw const ConflictException();
    return saved;
  }

  Future<void> deleteTask(int id) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('tasks', where: 'id = ?', whereArgs: [id]);
      await txn.delete('subtasks', where: 'task_id = ?', whereArgs: [id]);
      await txn.delete('task_deps', where: 'task_id = ? OR depends_on = ?', whereArgs: [id, id]);
      await txn.update('places', {'task_id': null}, where: 'task_id = ?', whereArgs: [id]);
      await txn.delete('task_contexts', where: 'task_id = ?', whereArgs: [id]);
    });
    await _removeAttachmentsOf(id);
  }

  /// Đánh dấu xong (hoặc bỏ qua, nếu [skip]) trong một giao dịch duy nhất.
  ///
  /// Với việc lặp lại, tạo đúng một lần kế tiếp ở tương lai theo lịch gốc.
  /// Nếu việc đã xong, hoặc lần kế tiếp đã được tạo trước đó (bỏ xong rồi xong
  /// lại, bấm nhanh nhiều lần), sẽ không tạo thêm.
  Future<CompletionResult> completeTask(int id, DateTime now, {bool skip = false}) async {
    return (await db).transaction((txn) async {
      final rows = await txn.query('tasks', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return const CompletionResult(found: false);
      final task = Task.fromMap(rows.first);
      if (task.done) return CompletionResult(task: task, alreadyDone: true);

      var nextId = task.nextId;
      Task? created;
      if (nextId != null) {
        final exists = await txn.query('tasks', columns: ['id'], where: 'id = ? AND deleted_at IS NULL', whereArgs: [nextId]);
        if (exists.isEmpty) nextId = null; // Lần kế tiếp đã bị xoá: được tạo lại.
      }
      final slot = task.nextSlot(now: now);
      if (nextId == null && slot != null) {
        final next = Task(
          title: task.title,
          description: task.description,
          dueAt: slot.at,
          priority: task.priority,
          rule: task.rule,
          repeatAnchor: task.anchor,
          occurrenceIndex: slot.index,
          occurrenceAt: slot.at,
          tag: task.tag,
          noteId: task.noteId,
          remindBefore: task.remindBefore,
          durationMin: task.durationMin,
          listId: task.listId,
          extraReminders: task.extraReminders,
          createdAt: now,
        );
        final map = next.toMap()..remove('id');
        nextId = await txn.insert('tasks', map);
        created = next.copyWith(id: nextId);
        final subs = await txn.query('subtasks', where: 'task_id = ?', whereArgs: [id], orderBy: 'position');
        for (final sub in subs) {
          await txn.insert('subtasks', {'task_id': nextId, 'title': sub['title'], 'done': 0, 'position': sub['position']});
        }
        // 5.4: lần lặp kế tiếp giữ nhắc theo ngữ cảnh (chưa nhắc lần nào).
        await txn.rawInsert(
            'INSERT OR REPLACE INTO task_contexts (task_id, kind, device, device_name) '
            'SELECT ?, kind, device, device_name FROM task_contexts WHERE task_id = ?',
            [nextId, id]);
        // 5.4.1: lần lặp kế tiếp dùng chung tệp đính kèm (tệp chỉ bị xoá khi
        // không còn lần nào dùng).
        await txn.rawInsert(
            'INSERT INTO task_attachments (task_id, kind, file, name, size, duration_ms, created_at) '
            'SELECT ?, kind, file, name, size, duration_ms, created_at FROM task_attachments WHERE task_id = ? ORDER BY id',
            [nextId, id]);
      }
      final completed = await updateTask(
        task.copyWith(done: true, skipped: skip, completedAt: now, clearSnooze: true, nextId: nextId),
        executor: txn,
      );
      // Thưởng một lần cho mỗi việc (mỗi lần lặp là một việc riêng, có mã riêng).
      final reward = skip
          ? RewardGrant.none
          : await grantReward(txn,
              source: RewardSource.task,
              key: '$id',
              seeds: RewardRules.taskSeeds,
              growth: RewardRules.taskGrowth,
              now: now,
              occurrence: task.occurrenceIndex);
      return CompletionResult(task: completed, created: created, reward: reward);
    });
  }

  /// Bỏ đánh dấu xong. Giữ liên kết tới lần kế tiếp để không tạo trùng.
  Future<Task?> reopenTask(int id) async {
    final t = await getTask(id);
    if (t == null || !t.done) return t;
    return updateTask(t.copyWith(done: false, skipped: false, clearCompleted: true));
  }

  /// Lưu thời điểm hoãn thông báo.
  Future<Task?> snoozeTask(int id, DateTime until) async {
    final t = await getTask(id);
    if (t == null || t.done) return null;
    return updateTask(t.copyWith(snoozedUntil: until));
  }

  /// Dời hạn riêng cho lần này; lịch lặp (mốc gốc, các lần sau) giữ nguyên.
  Future<Task?> rescheduleTask(int id, DateTime due) async {
    final t = await getTask(id);
    if (t == null) return null;
    return updateTask(t.copyWith(
      dueAt: due,
      // Việc chưa có lịch: lần này trở thành mốc của chính nó.
      occurrenceAt: t.slotAt ?? due,
      clearSnooze: true,
      done: false,
      clearCompleted: true,
    ));
  }

  /// Dồn các việc lặp bị lỡ: nếu một lần lặp chưa xong mà lần kế tiếp theo
  /// lịch đã tới, chuyển việc sang lần mới nhất đã tới và đếm số lần bị lỡ.
  /// Nhờ vậy luôn chỉ có một việc mở cho mỗi lịch lặp và lời nhắc định kỳ
  /// không bị mất. Trả về các việc đã được dời.
  Future<List<Task>> rollForward(DateTime now) async {
    final d = await db;
    final rows = await d.query('tasks',
        where: 'done = 0 AND deleted_at IS NULL AND repeat_rule != 0 AND due_at IS NOT NULL');
    final changed = <Task>[];
    for (final t in rows.map(Task.fromMap)) {
      final next = t.followingSlot();
      if (next == null || next.at.isAfter(now)) continue;
      final latest = latestSlotAtOrBefore(t.anchor!, t.rule, now);
      if (latest == null || latest.index <= t.occurrenceIndex) continue;
      try {
        changed.add(await updateTask(t.copyWith(
          dueAt: latest.at,
          occurrenceAt: latest.at,
          occurrenceIndex: latest.index,
          missedCount: t.missedCount + (latest.index - t.occurrenceIndex),
          clearSnooze: true,
        )));
      } on ConflictException {
        // Vừa có thay đổi khác: lần mở app sau sẽ xử lý.
      }
    }
    return changed;
  }

  /// Nhân bản một việc (kể cả checklist, chưa tích), là việc mới chưa xong.
  Future<Task?> duplicateTask(int id, DateTime now) async {
    return (await db).transaction((txn) async {
      final rows = await txn.query('tasks', where: 'id = ?', whereArgs: [id]);
      if (rows.isEmpty) return null;
      final src = Task.fromMap(rows.first);
      final copy = Task(
        title: '${src.title} (bản sao)',
        description: src.description,
        dueAt: src.dueAt,
        priority: src.priority,
        rule: src.rule,
        repeatAnchor: src.rule.repeats ? src.dueAt : null,
        occurrenceAt: src.dueAt,
        tag: src.tag,
        remindBefore: src.remindBefore,
        durationMin: src.durationMin,
        listId: src.listId,
        extraReminders: src.extraReminders,
        createdAt: now,
      );
      final map = copy.toMap()..remove('id');
      final newId = await txn.insert('tasks', map);
      final subs = await txn.query('subtasks', where: 'task_id = ?', whereArgs: [id], orderBy: 'position');
      for (final s in subs) {
        await txn.insert('subtasks', {'task_id': newId, 'title': s['title'], 'done': 0, 'position': s['position']});
      }
      return copy.copyWith(id: newId);
    });
  }

  // ---- Việc con ----

  Future<Map<int, List<Subtask>>> getAllSubtasks() async {
    final rows = await (await db).query('subtasks', orderBy: 'task_id, position');
    final result = <int, List<Subtask>>{};
    for (final s in rows.map(Subtask.fromMap)) {
      result.putIfAbsent(s.taskId!, () => []).add(s);
    }
    return result;
  }

  /// Thay toàn bộ việc con của một việc bằng [items].
  Future<void> replaceSubtasks(int taskId, List<Subtask> items) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('subtasks', where: 'task_id = ?', whereArgs: [taskId]);
      for (var i = 0; i < items.length; i++) {
        final map = items[i].copyWith(taskId: taskId, position: i).toMap()..remove('id');
        await txn.insert('subtasks', map);
      }
    });
  }

  /// Lưu việc và checklist trong cùng một giao dịch: hoặc cả hai, hoặc không gì.
  Future<Task> saveTaskWithSubtasks(Task t, List<Subtask>? subs) async {
    final d = await db;
    return d.transaction((txn) async {
      Task saved;
      if (t.id == null) {
        final map = t.toMap()..remove('id');
        saved = t.copyWith(id: await txn.insert('tasks', map));
      } else {
        saved = await updateTask(t, executor: txn);
      }
      if (subs != null) {
        await txn.delete('subtasks', where: 'task_id = ?', whereArgs: [saved.id]);
        for (var i = 0; i < subs.length; i++) {
          final map = subs[i].copyWith(taskId: saved.id, position: i).toMap()..remove('id');
          await txn.insert('subtasks', map);
        }
      }
      return saved;
    });
  }

  Future<void> setSubtaskDone(int id, bool done) async {
    await (await db).update('subtasks', {'done': done ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  // ---- Nhãn ----

  Future<List<TagInfo>> getTags() async {
    final rows = await (await db).query('tags', orderBy: 'name COLLATE NOCASE');
    return rows.map(TagInfo.fromMap).toList();
  }

  Future<void> upsertTag(TagInfo t) async {
    await (await db).insert('tags', t.toMap()..remove('id'), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> deleteTag(String name) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('tags', where: 'name = ?', whereArgs: [name]);
      await txn.update('tasks', {'tag': ''}, where: 'tag = ?', whereArgs: [name]);
      await txn.update('notes', {'tag': ''}, where: 'tag = ?', whereArgs: [name]);
    });
  }

  // ---- Ghi chú ----

  Future<List<Note>> getNotes() async {
    final rows = await (await db).query('notes', orderBy: 'pinned DESC, updated_at DESC');
    return rows.map(Note.fromMap).toList();
  }

  Future<Note> insertNote(Note n) async {
    final map = n.toMap();
    if (n.id == null) map.remove('id');
    final id = await (await db).insert('notes', map);
    return n.copyWith(id: id);
  }

  Future<void> updateNote(Note n) async {
    await (await db).update('notes', n.toMap(), where: 'id = ?', whereArgs: [n.id]);
  }

  /// Xoá ghi chú. Ảnh của ghi chú được giữ lại để "Hoàn tác" còn đủ ảnh;
  /// [purgeOrphanImages] dọn sau.
  Future<void> deleteNote(int id) async {
    await (await db).delete('notes', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<NoteImage>> getNoteImages() async =>
      (await (await db).query('note_images', orderBy: 'note_id, position, id')).map(NoteImage.fromMap).toList();

  /// Chép ảnh (đã nén) vào thư mục của app và gắn vào ghi chú.
  Future<NoteImage> addNoteImage(int noteId, List<int> bytes, DateTime now, {String ext = 'jpg'}) async {
    final dir = Directory(await imagesDir);
    await dir.create(recursive: true);
    final name = 'img_${now.millisecondsSinceEpoch}_${newUid().substring(0, 8)}.$ext';
    final f = File(p.join(dir.path, name));
    await f.writeAsBytes(bytes, flush: true);
    try {
      final d = await db;
      final pos = (await d.rawQuery('SELECT COALESCE(MAX(position), -1) + 1 AS p FROM note_images WHERE note_id = ?', [noteId]))
          .first['p'] as int;
      final id = await d.insert('note_images', {'note_id': noteId, 'file': name, 'position': pos, 'created_at': now.millisecondsSinceEpoch});
      return NoteImage(id, noteId, name, pos);
    } catch (e) {
      try {
        await f.delete();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> removeNoteImage(int id) async {
    final d = await db;
    final rows = await d.query('note_images', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    await d.delete('note_images', where: 'id = ?', whereArgs: [id]);
    try {
      await File(p.join(await imagesDir, rows.first['file'] as String)).delete();
    } catch (_) {}
  }

  // ---- Tệp đính kèm của việc (5.4) ----

  /// Thư mục chứa tệp đính kèm (cạnh file cơ sở dữ liệu).
  Future<String> get attachmentsDir async => p.join(p.dirname(await _path), 'attachments');

  Future<List<TaskAttachment>> getAttachments() async =>
      (await (await db).query('task_attachments', orderBy: 'task_id, id')).map(TaskAttachment.fromMap).toList();

  /// Đường dẫn cho một tệp mới (chưa ghi). Dùng cho ghi âm: ghi thẳng vào đây.
  Future<String> newAttachmentPath(String original, DateTime now, {String fallbackExt = 'bin'}) async {
    final dir = Directory(await attachmentsDir);
    await dir.create(recursive: true);
    return p.join(dir.path, attachmentFileName(original, now.millisecondsSinceEpoch, newUid().substring(0, 8), fallbackExt: fallbackExt));
  }

  /// Gắn một tệp đã nằm trong thư mục đính kèm ([path] từ [newAttachmentPath]).
  Future<TaskAttachment> addAttachmentFile(int taskId, String path, DateTime now,
      {required AttachKind kind, required String name, int durationMs = 0}) async {
    final f = File(path);
    final file = p.basename(path);
    if (!isSafeAttachmentName(file) || p.dirname(path) != await attachmentsDir) {
      throw ArgumentError('Tệp đính kèm không hợp lệ');
    }
    try {
      final d = await db;
      final n = Sqflite.firstIntValue(await d.rawQuery('SELECT COUNT(*) FROM task_attachments WHERE task_id = ?', [taskId])) ?? 0;
      if (n >= maxAttachmentsPerTask) throw StateError('Mỗi việc đính kèm tối đa $maxAttachmentsPerTask tệp.');
      final size = await f.length();
      final row = {
        'task_id': taskId,
        'kind': kind.name,
        'file': file,
        'name': name.trim().isEmpty ? file : name.trim(),
        'size': size,
        'duration_ms': durationMs,
        'created_at': now.millisecondsSinceEpoch,
      };
      final id = await d.insert('task_attachments', row);
      return TaskAttachment.fromMap({...row, 'id': id});
    } catch (e) {
      try {
        await f.delete();
      } catch (_) {}
      rethrow;
    }
  }

  /// Chép [bytes] vào thư mục đính kèm rồi gắn vào việc.
  Future<TaskAttachment> addAttachment(int taskId, List<int> bytes, DateTime now,
      {required String name, AttachKind? kind, int durationMs = 0}) async {
    if (bytes.length > maxAttachmentBytes) throw StateError('Tệp lớn hơn ${formatBytes(maxAttachmentBytes)}.');
    final path = await newAttachmentPath(name, now);
    await File(path).writeAsBytes(bytes, flush: true);
    return addAttachmentFile(taskId, path, now, kind: kind ?? guessKind(name), name: name, durationMs: durationMs);
  }

  Future<void> removeAttachment(int id) async {
    final d = await db;
    final rows = await d.query('task_attachments', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    await d.delete('task_attachments', where: 'id = ?', whereArgs: [id]);
    await _deleteAttachmentFile(rows.first['file'] as String);
  }

  Future<void> renameAttachment(int id, String name) async {
    if (name.trim().isEmpty) return;
    await (await db).update('task_attachments', {'name': name.trim()}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> _removeAttachmentsOf(int taskId) async {
    final d = await db;
    final rows = await d.query('task_attachments', columns: ['file'], where: 'task_id = ?', whereArgs: [taskId]);
    await d.delete('task_attachments', where: 'task_id = ?', whereArgs: [taskId]);
    for (final r in rows) {
      await _deleteAttachmentFile(r['file'] as String);
    }
  }

  /// Xoá tệp nếu không còn dòng đính kèm nào dùng nó (lần lặp dùng chung tệp).
  Future<void> _deleteAttachmentFile(String file) async {
    if (!isSafeAttachmentName(file)) return;
    final d = await db;
    final still = Sqflite.firstIntValue(await d.rawQuery('SELECT COUNT(*) FROM task_attachments WHERE file = ?', [file])) ?? 0;
    if (still > 0) return;
    try {
      await File(p.join(await attachmentsDir, file)).delete();
    } catch (_) {}
  }

  /// Thùng rác của tệp đính kèm: tệp không còn dòng nào dùng (ví dụ sau khi
  /// khôi phục bản sao lưu cũ) nằm ở đây [attachmentTrashDays] ngày trước khi
  /// bị xoá, để khôi phục lại bản dự phòng vẫn còn tệp.
  Future<String> get attachmentTrashDir async => p.join(p.dirname(await _path), 'attachments_trash');

  /// Dọn: dòng đính kèm của việc đã xoá hẳn; tệp không dòng nào dùng chuyển
  /// vào thùng rác; tệp trong thùng rác quá [attachmentTrashDays] ngày thì xoá.
  Future<int> purgeOrphanAttachments({DateTime? now}) async {
    final d = await db;
    final at = now ?? DateTime.now();
    var n = 0;
    final rows = await d.rawQuery('SELECT id, file FROM task_attachments WHERE task_id NOT IN (SELECT id FROM tasks)');
    for (final r in rows) {
      await d.delete('task_attachments', where: 'id = ?', whereArgs: [r['id']]);
      n++;
    }
    final dir = Directory(await attachmentsDir);
    final trash = Directory(await attachmentTrashDir);
    if (await dir.exists()) {
      final keep = {for (final r in await d.query('task_attachments', columns: ['file'])) r['file'] as String};
      final cutoff = at.subtract(const Duration(hours: 1));
      await for (final e in dir.list()) {
        if (e is! File) continue;
        final name = p.basename(e.path);
        // Bỏ qua tệp vừa tạo (có thể đang ghi âm / đang gắn vào việc mới).
        if (keep.contains(name) || !(await e.lastModified()).isBefore(cutoff)) continue;
        try {
          await trash.create(recursive: true);
          final moved = await e.rename(p.join(trash.path, name));
          await moved.setLastModified(at); // Ngày vào thùng rác.
          n++;
        } catch (_) {}
      }
    }
    if (await trash.exists()) {
      final limit = at.subtract(const Duration(days: attachmentTrashDays));
      await for (final e in trash.list()) {
        if (e is File && (await e.lastModified()).isBefore(limit)) {
          try {
            await e.delete();
          } catch (_) {}
        }
      }
    }
    return n;
  }

  /// Sau khi khôi phục: đưa tệp cần dùng từ thùng rác về; dòng nào không còn
  /// tệp (bản sao lưu không kèm tệp đó và máy cũng không có) thì bỏ.
  Future<int> _settleAttachmentFiles() async {
    final d = await db;
    final dir = await attachmentsDir;
    final trash = await attachmentTrashDir;
    var dropped = 0;
    for (final r in await d.query('task_attachments', columns: ['id', 'file'])) {
      final name = r['file'] as String;
      final f = File(p.join(dir, name));
      if (await f.exists()) continue;
      final t = File(p.join(trash, name));
      if (await t.exists()) {
        await Directory(dir).create(recursive: true);
        await t.rename(f.path);
        continue;
      }
      await d.delete('task_attachments', where: 'id = ?', whereArgs: [r['id']]);
      dropped++;
    }
    return dropped;
  }

  // ---- Nhắc theo ngữ cảnh (5.4) ----

  Future<Map<int, ContextTrigger>> getContexts() async => {
        for (final r in await (await db).query('task_contexts')) r['task_id'] as int: ContextTrigger.fromMap(r),
      };

  /// Đặt ([c] khác null) hoặc bỏ ngữ cảnh của việc [taskId].
  Future<void> setContext(int taskId, ContextTrigger? c) async {
    final d = await db;
    if (c == null) {
      await d.delete('task_contexts', where: 'task_id = ?', whereArgs: [taskId]);
    } else {
      await d.insert('task_contexts', c.forTask(taskId).toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> markContextFired(int taskId, DateTime at) async =>
      (await db).update('task_contexts', {'last_fired': at.millisecondsSinceEpoch}, where: 'task_id = ?', whereArgs: [taskId]);

  // ---- Mẫu kế hoạch ----

  Future<List<PlanTemplate>> getPlanTemplates() async =>
      (await (await db).query('plan_templates', orderBy: 'name COLLATE NOCASE')).map(PlanTemplate.fromMap).toList();

  Future<void> savePlanTemplate(String name, List<PlanItem> items, DateTime now) async {
    await (await db).insert('plan_templates', {
      'name': name,
      'items': jsonEncode([for (final i in items) i.toJson()]),
      'created_at': now.millisecondsSinceEpoch,
    });
  }

  Future<void> deletePlanTemplate(int id) async => (await db).delete('plan_templates', where: 'id = ?', whereArgs: [id]);

  /// Tạo nhiều việc trong một giao dịch (hoặc tất cả, hoặc không gì).
  Future<List<Task>> insertTasks(List<Task> tasks) async {
    final out = <Task>[];
    await (await db).transaction((txn) async {
      for (final t in tasks) {
        final map = t.toMap()..remove('id');
        out.add(t.copyWith(id: await txn.insert('tasks', map)));
      }
    });
    return out;
  }

  /// Xoá ảnh không còn thuộc ghi chú nào (và tệp ảnh trên máy).
  Future<int> purgeOrphanImages() async {
    final d = await db;
    final rows = await d.rawQuery('SELECT id, file FROM note_images WHERE note_id NOT IN (SELECT id FROM notes)');
    if (rows.isEmpty) return 0;
    final dir = await imagesDir;
    for (final r in rows) {
      await d.delete('note_images', where: 'id = ?', whereArgs: [r['id']]);
      try {
        await File(p.join(dir, r['file'] as String)).delete();
      } catch (_) {}
    }
    return rows.length;
  }

  // ---- Mẫu công việc ----

  Future<List<TaskTemplate>> getTemplates() async {
    final rows = await (await db).query('templates', orderBy: 'name COLLATE NOCASE');
    return rows.map(TaskTemplate.fromMap).toList();
  }

  Future<TaskTemplate> insertTemplate(TaskTemplate t) async {
    final map = t.toMap()..remove('id');
    final id = await (await db).insert('templates', map);
    return TaskTemplate.fromMap({...map, 'id': id});
  }

  Future<void> deleteTemplate(int id) async {
    await (await db).delete('templates', where: 'id = ?', whereArgs: [id]);
  }

  // ---- Thói quen ----

  Future<List<Habit>> getHabits() async {
    final rows = await (await db).query('habits', orderBy: 'paused, id');
    return rows.map(Habit.fromMap).toList();
  }

  Future<Habit> saveHabit(Habit h) async {
    final d = await db;
    final map = h.toMap();
    if (h.id == null) {
      map.remove('id');
      return h.copyWith(id: await d.insert('habits', map));
    }
    await d.update('habits', map, where: 'id = ?', whereArgs: [h.id]);
    return h;
  }

  Future<void> deleteHabit(int id) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('habits', where: 'id = ?', whereArgs: [id]);
      await txn.delete('habit_logs', where: 'habit_id = ?', whereArgs: [id]);
    });
  }

  /// habitId → (dayKey → giá trị), chỉ lấy từ ngày [since] (null = tất cả).
  Future<Map<int, Map<int, int>>> getHabitLogs({DateTime? since}) async {
    final rows = await (await db).query('habit_logs',
        where: since == null ? null : 'day >= ?', whereArgs: since == null ? null : [dayKey(since)]);
    final out = <int, Map<int, int>>{};
    for (final r in rows) {
      out.putIfAbsent(r['habit_id'] as int, () => {})[r['day'] as int] = r['value'] as int;
    }
    return out;
  }

  /// Đặt giá trị của một ngày (ghi đè, dùng cả khi sửa nhập nhầm). 0 = xoá.
  /// Nếu [now] được truyền và ngày đó là hôm nay, đạt mục tiêu lần đầu trong
  /// ngày sẽ được thưởng (cùng giao dịch; ghi tăng / giảm / tăng lại không
  /// thưởng thêm). Sửa ngày cũ không bao giờ được thưởng.
  Future<RewardGrant> setHabitValue(int habitId, int day, int value, {DateTime? now}) async {
    return (await db).transaction((txn) async {
      if (value <= 0) {
        await txn.delete('habit_logs', where: 'habit_id = ? AND day = ?', whereArgs: [habitId, day]);
        return RewardGrant.none;
      }
      await txn.insert('habit_logs', {'habit_id': habitId, 'day': day, 'value': value},
          conflictAlgorithm: ConflictAlgorithm.replace);
      if (now == null || dayKey(now) != day) return RewardGrant.none;
      final rows = await txn.query('habits', columns: ['target'], where: 'id = ?', whereArgs: [habitId]);
      if (rows.isEmpty || value < ((rows.first['target'] as int?) ?? 1)) return RewardGrant.none;
      return grantReward(txn,
          source: RewardSource.habit,
          key: '$habitId:$day',
          seeds: RewardRules.habitSeeds,
          growth: RewardRules.habitGrowth,
          now: now,
          occurrence: day);
    });
  }

  // ---- Tập trung ----

  Future<FocusSession> insertFocusSession(FocusSession s) async {
    final map = s.toMap()..remove('id');
    final id = await (await db).insert('focus_sessions', map);
    return FocusSession.fromMap({...map, 'id': id});
  }

  Future<List<FocusSession>> getFocusSessions({DateTime? since}) async {
    final rows = await (await db).query('focus_sessions',
        where: since == null ? null : 'started_at >= ?',
        whereArgs: since == null ? null : [since.millisecondsSinceEpoch],
        orderBy: 'started_at DESC');
    return rows.map(FocusSession.fromMap).toList();
  }

  /// Kết thúc phiên tập trung trong một giao dịch: ghi lịch sử, cộng phút cho
  /// khu vườn (nếu bật) và xoá trạng thái đang chạy. Ghi lại cùng một phiên
  /// (cùng giờ bắt đầu) lần thứ hai sẽ không tạo bản ghi trùng.
  /// Lỗi thì không có gì thay đổi: trạng thái đang chạy vẫn còn để thử lại.
  ///
  /// Phần thưởng tính theo số phút thực tế ([FocusSession.actualSec]), không
  /// theo thời lượng dự kiến; giờ nghỉ không được thưởng. [onReward] nhận
  /// kết quả cấp thưởng (nếu có).
  Future<FocusSession> finishFocusSession(FocusSession s,
      {String? gardenKind, required DateTime now, void Function(RewardGrant)? onReward}) async {
    return (await db).transaction((txn) async {
      final existing = await txn.query('focus_sessions',
          where: 'started_at = ?', whereArgs: [s.startedAt.millisecondsSinceEpoch], limit: 1);
      FocusSession saved;
      if (existing.isNotEmpty) {
        saved = FocusSession.fromMap(existing.first);
      } else {
        final map = s.toMap()..remove('id');
        final id = s.actualSec > 0 ? await txn.insert('focus_sessions', map) : null;
        saved = FocusSession.fromMap({...map, 'id': id});
        final minutes = s.actualSec ~/ 60;
        if (gardenKind != null && !s.isBreak && minutes > 0) {
          final rows = await txn.query('garden', where: 'completed_at IS NULL');
          final before = rows.map(GardenPlant.fromMap).toList();
          final after = growGarden(before, minutes, kind: gardenKind, now: now);
          for (final p in after) {
            final map = p.toMap()..remove('id');
            if (p.id == null) {
              await txn.insert('garden', map);
            } else {
              await txn.update('garden', map, where: 'id = ?', whereArgs: [p.id]);
            }
          }
        }
        if (!s.isBreak && id != null) {
          final seeds = RewardRules.focusSeeds(s.actualSec);
          final grant = await grantReward(txn,
              source: RewardSource.focus,
              key: '${s.startedAt.millisecondsSinceEpoch}',
              seeds: seeds,
              growth: seeds,
              now: now);
          onReward?.call(grant);
        }
      }
      await txn.delete('settings', where: 'key = ?', whereArgs: ['focus_state']);
      return saved;
    });
  }

  // ---- Danh sách ----

  Future<List<TaskList>> getLists() async =>
      (await (await db).query('lists', orderBy: 'archived, position, id')).map(TaskList.fromMap).toList();

  Future<TaskList> saveList(TaskList l) async {
    final d = await db;
    final map = l.toMap()..remove('id');
    if (l.id == null) return l.copyWith(id: await d.insert('lists', map));
    await d.update('lists', map, where: 'id = ?', whereArgs: [l.id]);
    return l;
  }

  /// Xoá danh sách: các việc trong đó được giữ lại và chuyển về Hộp thư chung.
  Future<void> deleteList(int id) async {
    await (await db).transaction((txn) async {
      await txn.rawUpdate('UPDATE tasks SET list_id = NULL, version = version + 1 WHERE list_id = ?', [id]);
      await txn.delete('lists', where: 'id = ?', whereArgs: [id]);
    });
  }

  // ---- Sổ ghi chú ----

  Future<List<NotebookMeta>> getNotebookMeta() async =>
      (await (await db).query('notebooks')).map(NotebookMeta.fromMap).toList();

  Future<void> saveNotebookMeta(NotebookMeta m) async =>
      (await db).insert('notebooks', m.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);

  // ---- Tổng kết ngày ----

  Future<List<DayReview>> getReviews({int limit = 60}) async =>
      (await (await db).query('day_reviews', orderBy: 'day DESC', limit: limit)).map(DayReview.fromMap).toList();

  /// Lưu tổng kết ngày và (tuỳ chọn) chọn ba việc quan trọng cho ngày [topDay].
  /// Mọi thay đổi trong một giao dịch.
  Future<void> saveReview(DayReview r, {int? topDay, List<int> topIds = const []}) async {
    await (await db).transaction((txn) async {
      await txn.insert('day_reviews', r.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      if (topDay != null) {
        await txn.rawUpdate('UPDATE tasks SET top_day = NULL, version = version + 1 WHERE top_day = ?', [topDay]);
        for (final id in topIds.take(3)) {
          await txn.rawUpdate('UPDATE tasks SET top_day = ?, version = version + 1 WHERE id = ?', [topDay, id]);
        }
      }
    });
  }

  // ---- Khu vườn ----

  Future<List<GardenPlant>> getGarden() async =>
      (await (await db).query('garden', orderBy: 'planted_at')).map(GardenPlant.fromMap).toList();

  // ---- Sao lưu ----

  /// Các bảng dữ liệu được sao lưu (cài đặt thuộc về máy, không sao lưu).
  static const dataTables = [
    'tasks', 'subtasks', 'notes', 'tags', 'templates', 'habits', 'habit_logs', 'focus_sessions',
    'lists', 'notebooks', 'day_reviews', 'garden',
    ...companionTables,
    ...v8Tables,
  ];

  /// Bảng thêm ở bản 8. File cũ chưa có: [v8Independent] giữ nguyên dữ liệu
  /// hiện có, các bảng còn lại (tham chiếu mã việc / ghi chú) được làm trống.
  static const v8Tables = ['task_deps', 'note_images', 'plan_templates', 'countdowns', 'places'];
  static const v8Independent = {'plan_templates', 'countdowns', 'places'};

  /// Thư mục chứa ảnh ghi chú (cạnh file cơ sở dữ liệu).
  Future<String> get imagesDir async => p.join(p.dirname(await _path), 'note_images');

  /// Bảng của Góc đồng hành. File sao lưu cũ chưa có các bảng này thì dữ
  /// liệu đồng hành hiện tại được giữ nguyên khi khôi phục.
  static const companionTables = ['pets', 'pet_milestones', 'wallet', 'owned_items', 'reward_tx'];

  /// Đọc toàn bộ dữ liệu để ghi ra file sao lưu.
  ///
  /// [attachBudget]: tổng số byte tệp đính kèm được kèm vào (tệp nhỏ trước).
  /// 0 = chỉ ghi danh sách tệp, không kèm nội dung (bản tự động, bản dự phòng:
  /// tệp vẫn nằm trên máy). Số tệp không kèm được ghi ở `task_attachment_skipped`.
  Future<Map<String, Object?>> exportAll({DateTime? now, int attachBudget = 0}) async {
    final d = await db;
    final (files, skipped) = await _readAttachmentFiles(d, attachBudget);
    return {
      'app': backupAppId,
      'version': version,
      'exported_at': (now ?? DateTime.now()).toIso8601String(),
      for (final t in dataTables) t: await d.query(t),
      'note_image_files': await _readImageFiles(d),
      'task_attachments': await d.query('task_attachments'),
      'task_attachment_files': files,
      if (skipped > 0) 'task_attachment_skipped': skipped,
      'task_contexts': await d.query('task_contexts'),
      // Khoá đã bọc của ghi chú bí mật (không có PIN thì không mở được).
      if (await getSetting('vault') case final v?) 'vault': jsonDecode(v),
    };
  }

  /// Ghi một bản dự phòng vào thư mục dữ liệu của app (trước khi khôi phục).
  /// Ném lỗi nếu không ghi được.
  Future<String> writeSafetyBackup(DateTime now) async {
    final data = await exportAll(now: now);
    final dir = p.dirname(await _path);
    String two(int n) => n.toString().padLeft(2, '0');
    final name = 'du_phong_truoc_khoi_phuc_${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.json';
    final file = File(p.join(dir, name));
    await file.writeAsString(jsonEncode(data), flush: true);
    // Kiểm tra lại: đọc được và hợp lệ.
    validateBackup(jsonDecode(await file.readAsString()), currentVersion: version);
    return file.path;
  }

  /// Thay dữ liệu hiện tại bằng [data]. [data] phải được kiểm tra bằng
  /// [validateBackup] trước. Toàn bộ nằm trong một giao dịch: lỗi giữa chừng
  /// thì dữ liệu cũ được giữ nguyên.
  Future<void> importAll(Map<String, dynamic> data) async {
    validateBackup(data, currentVersion: version);
    final taskIds = {for (final t in (data['tasks'] as List? ?? const [])) (t as Map)['id'] as int};
    validateAttachments(data, taskIds);
    validateContexts(data, taskIds);
    final d = await db;
    await d.transaction((txn) async {
      for (final t in dataTables) {
        if (companionTables.contains(t) && data[t] == null) continue; // File cũ: giữ dữ liệu hiện có.
        if (v8Independent.contains(t) && data[t] == null) continue;
        await txn.delete(t);
        for (final row in (data[t] as List? ?? const [])) {
          // Bỏ giá trị null để cột dùng mặc định (file cũ có thể thiếu cột mới).
          final map = Map<String, Object?>.from(row as Map)..removeWhere((k, v) => v == null);
          await txn.insert(t, map);
        }
      }
      await txn.execute(
          'UPDATE tasks SET repeat_anchor = due_at WHERE repeat_anchor IS NULL AND repeat_rule != 0 AND due_at IS NOT NULL');
      await txn.execute('INSERT OR IGNORE INTO wallet (id, balance, earned) VALUES (1, 0, 0)');
      await txn.execute('UPDATE places SET task_id = NULL WHERE task_id IS NOT NULL AND task_id NOT IN (SELECT id FROM tasks)');
      // Khôi phục là thay toàn bộ dữ liệu trên máy, không phải xoá: không gửi
      // "đã xoá" lên máy chủ đồng bộ.
      await txn.delete('tombstones');
      // 5.4: đính kèm. File cũ không có thì làm trống (mã việc đã đổi).
      await txn.delete('task_attachments');
      for (final row in (data['task_attachments'] as List? ?? const [])) {
        final map = Map<String, Object?>.from(row as Map)..removeWhere((k, v) => v == null);
        await txn.insert('task_attachments', map);
      }
      await txn.delete('task_contexts');
      for (final row in (data['task_contexts'] as List? ?? const [])) {
        final map = Map<String, Object?>.from(row as Map)..removeWhere((k, v) => v == null);
        await txn.insert('task_contexts', map);
      }
    });
    await _writeImageFiles(data['note_image_files']);
    await _writeAttachmentFiles(data['task_attachment_files']);
    await _settleAttachmentFiles();
  }

  Future<(Map<String, String>, int)> _readAttachmentFiles(Database d, int budget) async {
    final dir = await attachmentsDir;
    final out = <String, String>{};
    final sized = <(String, int)>[];
    for (final r in await d.query('task_attachments', columns: ['file'], distinct: true)) {
      final f = File(p.join(dir, r['file'] as String));
      if (await f.exists()) sized.add((r['file'] as String, await f.length()));
    }
    sized.sort((a, b) => a.$2.compareTo(b.$2));
    var used = 0, skipped = 0;
    for (final (name, size) in sized) {
      if (used + size > budget) {
        skipped++;
        continue;
      }
      used += size;
      out[name] = base64Encode(await File(p.join(dir, name)).readAsBytes());
    }
    return (out, skipped);
  }

  Future<void> _writeAttachmentFiles(Object? files) async {
    if (files is! Map) return;
    final dir = Directory(await attachmentsDir);
    await dir.create(recursive: true);
    for (final e in files.entries) {
      final name = e.key as String;
      if (!isSafeAttachmentName(name) || e.value is! String) continue;
      await File(p.join(dir.path, name)).writeAsBytes(base64Decode(e.value as String), flush: true);
    }
  }

  Future<Map<String, String>> _readImageFiles(Database d) async {
    final dir = await imagesDir;
    final out = <String, String>{};
    for (final r in await d.query('note_images', columns: ['file'])) {
      final f = File(p.join(dir, r['file'] as String));
      if (await f.exists()) out[r['file'] as String] = base64Encode(await f.readAsBytes());
    }
    return out;
  }

  Future<void> _writeImageFiles(Object? files) async {
    if (files is! Map) return;
    final dir = Directory(await imagesDir);
    await dir.create(recursive: true);
    for (final e in files.entries) {
      final name = e.key as String;
      if (!isSafeImageName(name) || e.value is! String) continue;
      await File(p.join(dir.path, name)).writeAsBytes(base64Decode(e.value as String), flush: true);
    }
  }
}

/// Kết quả của [AppDatabase.completeTask].
class CompletionResult {
  final bool found;
  final bool alreadyDone;
  final Task? task; // Việc sau khi đánh dấu xong.
  final Task? created; // Lần lặp kế tiếp vừa tạo (nếu có).
  final RewardGrant reward; // Hạt nắng / điểm phát triển vừa nhận.

  const CompletionResult({this.found = true, this.alreadyDone = false, this.task, this.created, this.reward = RewardGrant.none});
}
