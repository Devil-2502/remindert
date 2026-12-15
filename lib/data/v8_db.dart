/// Cơ sở dữ liệu phiên bản 8 (ReminderT 5.0): chỉ thêm bảng và cột.
///
/// * Mỗi bản ghi đồng bộ được có `uid` (mã toàn cục) và `changed_at` (giờ đổi
///   gần nhất, do trigger SQLite tự ghi) — nền cho đồng bộ tuỳ chọn. Xoá hẳn
///   một bản ghi để lại "bia mộ" trong bảng `tombstones`.
/// * Việc: `alarm` (nhắc kiểu báo thức), `dep_remind`; bảng `task_deps`.
/// * Ghi chú: `secret`, `cipher` (ghi chú bí mật đã mã hoá); bảng `note_images`.
/// * Bảng mới: `plan_templates`, `countdowns`, `places`.
library;

import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// Các bảng có mã toàn cục (đồng bộ được).
const syncedTables = ['tasks', 'notes', 'habits', 'habit_logs', 'lists', 'pets', 'countdowns', 'task_deps', 'subtasks'];

final _rnd = Random.secure();

/// Mã toàn cục ngẫu nhiên 128 bit (dạng hex 32 ký tự).
String newUid() {
  final b = StringBuffer();
  for (var i = 0; i < 16; i++) {
    b.write(_rnd.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return b.toString();
}

const _nowMs = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";

Future<void> createV8(DatabaseExecutor db) async {
  Future<void> addCol(String table, String col) async {
    final name = col.split(' ').first;
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    if (cols.any((c) => c['name'] == name)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $col');
  }

  await addCol('tasks', 'alarm INTEGER NOT NULL DEFAULT 0');
  await addCol('tasks', 'dep_remind INTEGER NOT NULL DEFAULT 0');
  await addCol('notes', 'secret INTEGER NOT NULL DEFAULT 0');
  await addCol('notes', "cipher TEXT NOT NULL DEFAULT ''");

  await db.execute('''
    CREATE TABLE IF NOT EXISTS task_deps (
      task_id INTEGER NOT NULL,
      depends_on INTEGER NOT NULL,
      PRIMARY KEY (task_id, depends_on),
      CHECK (task_id != depends_on)
    )''');
  await db.execute('CREATE INDEX IF NOT EXISTS idx_deps_on ON task_deps(depends_on)');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS note_images (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      note_id INTEGER NOT NULL,
      file TEXT NOT NULL,
      width INTEGER NOT NULL DEFAULT 0,
      height INTEGER NOT NULL DEFAULT 0,
      position INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL
    )''');
  await db.execute('CREATE INDEX IF NOT EXISTS idx_note_images ON note_images(note_id)');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS plan_templates (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      icon TEXT NOT NULL DEFAULT 'list',
      items TEXT NOT NULL DEFAULT '[]',
      created_at INTEGER NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS countdowns (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      icon TEXT NOT NULL DEFAULT 'cake',
      year INTEGER,
      month INTEGER NOT NULL CHECK (month BETWEEN 1 AND 12),
      day INTEGER NOT NULL CHECK (day BETWEEN 1 AND 31),
      lunar INTEGER NOT NULL DEFAULT 0,
      leap INTEGER NOT NULL DEFAULT 0,
      yearly INTEGER NOT NULL DEFAULT 1,
      remind TEXT NOT NULL DEFAULT '',
      on_today INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS places (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      lat REAL NOT NULL,
      lng REAL NOT NULL,
      radius INTEGER NOT NULL DEFAULT 150,
      on_enter INTEGER NOT NULL DEFAULT 1,
      on_exit INTEGER NOT NULL DEFAULT 0,
      task_id INTEGER,
      enabled INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS tombstones (
      tbl TEXT NOT NULL,
      uid TEXT NOT NULL,
      at INTEGER NOT NULL,
      PRIMARY KEY (tbl, uid)
    )''');

  for (final t in syncedTables) {
    await addCol(t, 'uid TEXT');
    await addCol(t, 'changed_at INTEGER NOT NULL DEFAULT 0');
    // Gán mã cho các bản ghi có sẵn (giữ nguyên mọi dữ liệu khác).
    await db.execute("UPDATE $t SET uid = lower(hex(randomblob(16))) WHERE uid IS NULL OR uid = ''");
    await db.execute('UPDATE $t SET changed_at = $_nowMs WHERE changed_at = 0');
    await db.execute('CREATE UNIQUE INDEX IF NOT EXISTS idx_${t}_uid ON $t(uid)');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_${t}_ins AFTER INSERT ON $t
      WHEN NEW.uid IS NULL OR NEW.uid = '' OR NEW.changed_at = 0
      BEGIN
        UPDATE $t SET uid = COALESCE(NULLIF(NEW.uid, ''), lower(hex(randomblob(16)))),
          changed_at = CASE WHEN NEW.changed_at = 0 THEN $_nowMs ELSE NEW.changed_at END
          WHERE rowid = NEW.rowid;
      END''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_${t}_upd AFTER UPDATE ON $t
      WHEN NEW.changed_at = OLD.changed_at
      BEGIN
        UPDATE $t SET changed_at = $_nowMs WHERE rowid = NEW.rowid;
      END''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_${t}_del AFTER DELETE ON $t
      WHEN OLD.uid IS NOT NULL
      BEGIN
        INSERT OR REPLACE INTO tombstones (tbl, uid, at) VALUES ('$t', OLD.uid, $_nowMs);
      END''');
  }
}

// ---------------------------------------------------------------------------
// Ảnh ghi chú
// ---------------------------------------------------------------------------

class NoteImage {
  final int id;
  final int noteId;
  final String file;
  final int position;
  const NoteImage(this.id, this.noteId, this.file, this.position);
  factory NoteImage.fromMap(Map<String, Object?> m) =>
      NoteImage(m['id'] as int, m['note_id'] as int, m['file'] as String, (m['position'] as int?) ?? 0);
}

/// Mẫu kế hoạch nhanh: nhiều việc tạo cùng lúc.
class PlanItem {
  final String title;
  final int dayOffset; // Số ngày sau ngày bắt đầu.
  final int? minute; // Giờ trong ngày (phút từ 0:00), null = không giờ.
  final int durationMin;
  const PlanItem(this.title, {this.dayOffset = 0, this.minute, this.durationMin = 0});

  Map<String, Object?> toJson() => {'t': title, 'd': dayOffset, if (minute != null) 'm': minute, if (durationMin > 0) 'l': durationMin};
  static PlanItem? fromJson(Object? j) {
    if (j is! Map || j['t'] is! String) return null;
    final m = j['m'];
    return PlanItem(j['t'] as String,
        dayOffset: (j['d'] as int?)?.clamp(0, 60) ?? 0, minute: m is int ? m.clamp(0, 1439) : null, durationMin: (j['l'] as int?)?.clamp(0, 480) ?? 0);
  }

  PlanItem copyWith({String? title, int? dayOffset, int? minute, bool clearMinute = false, int? durationMin}) => PlanItem(
        title ?? this.title,
        dayOffset: dayOffset ?? this.dayOffset,
        minute: clearMinute ? null : (minute ?? this.minute),
        durationMin: durationMin ?? this.durationMin,
      );
}

class PlanTemplate {
  final int? id; // null = mẫu có sẵn.
  final String name;
  final String icon;
  final List<PlanItem> items;
  const PlanTemplate({this.id, required this.name, this.icon = 'list', required this.items});

  factory PlanTemplate.fromMap(Map<String, Object?> m) {
    List<PlanItem> items = const [];
    try {
      final raw = jsonDecode(m['items'] as String);
      if (raw is List) items = raw.map(PlanItem.fromJson).whereType<PlanItem>().toList();
    } catch (_) {}
    return PlanTemplate(id: m['id'] as int?, name: m['name'] as String, icon: (m['icon'] as String?) ?? 'list', items: items);
  }
}

int _m(int h, [int min = 0]) => h * 60 + min;

/// Mẫu có sẵn (người dùng sửa từng việc trước khi lưu).
final builtInPlans = <PlanTemplate>[
  PlanTemplate(name: 'Buổi sáng', icon: 'sun', items: [
    PlanItem('Uống một cốc nước', minute: _m(6, 30), durationMin: 5),
    PlanItem('Vươn vai, tập nhẹ', minute: _m(6, 40), durationMin: 15),
    PlanItem('Ăn sáng', minute: _m(7), durationMin: 20),
    PlanItem('Xem lại việc hôm nay', minute: _m(7, 30), durationMin: 10),
  ]),
  PlanTemplate(name: 'Ôn thi', icon: 'book', items: [
    PlanItem('Lập danh sách phần cần ôn', minute: _m(19), durationMin: 20),
    PlanItem('Ôn phần khó nhất', minute: _m(19, 30), durationMin: 50),
    PlanItem('Làm đề thử', dayOffset: 1, minute: _m(19, 30), durationMin: 60),
    PlanItem('Xem lại lỗi sai', dayOffset: 2, minute: _m(19, 30), durationMin: 30),
  ]),
  PlanTemplate(name: 'Dọn nhà', icon: 'home', items: [
    PlanItem('Gom đồ không dùng', durationMin: 20),
    PlanItem('Lau bụi', durationMin: 20),
    PlanItem('Hút bụi, lau sàn', durationMin: 30),
    PlanItem('Đổ rác', durationMin: 5),
  ]),
  PlanTemplate(name: 'Du lịch', icon: 'flight', items: [
    PlanItem('Kiểm tra giấy tờ, vé'),
    PlanItem('Soạn đồ cá nhân', dayOffset: 1),
    PlanItem('Sạc đầy pin dự phòng', dayOffset: 1, minute: _m(21)),
    PlanItem('Đặt xe ra sân bay / bến xe', dayOffset: 1, minute: _m(20)),
  ]),
  PlanTemplate(name: 'Đi chợ', icon: 'cart', items: [
    PlanItem('Rau xanh'),
    PlanItem('Thịt / cá'),
    PlanItem('Trái cây'),
    PlanItem('Gia vị còn thiếu'),
  ]),
];

/// Đổi các mục kế hoạch thành việc nháp, tính từ ngày [start].
/// Mục có giờ: hạn = giờ bắt đầu + thời lượng (việc chiếm khung giờ).
/// Mục không giờ: việc chưa xếp lịch (không đặt lời nhắc).
List<Task> planToTasks(List<PlanItem> items, DateTime start, DateTime now, {int? listId}) {
  final day = DateTime(start.year, start.month, start.day);
  return [
    for (final it in items)
      if (it.title.trim().isNotEmpty)
        () {
          final m = it.minute;
          final begin = m == null ? null : DateTime(day.year, day.month, day.day + it.dayOffset, m ~/ 60, m % 60);
          final dur = begin == null ? 0 : it.durationMin;
          return Task(
            title: it.title.trim(),
            dueAt: begin?.add(Duration(minutes: dur)),
            durationMin: dur,
            listId: listId,
            createdAt: now,
          );
        }(),
  ];
}
