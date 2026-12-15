import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'backup_format.dart';
import 'database.dart';
import 'models.dart';
import 'planner_extra.dart';

/// Sao lưu tự động mỗi tuần vào bộ nhớ riêng của app, giữ 4 bản gần nhất.
const autoBackupKeep = 4;

bool autoBackupDue(DateTime? last, DateTime now) => last == null || now.difference(last) >= const Duration(days: 7);

class AutoBackupFile {
  final String path;
  final DateTime at;
  final int bytes;
  const AutoBackupFile(this.path, this.at, this.bytes);
}

final _name = RegExp(r'^ReminderT_tu_dong_(\d{8})_(\d{4})\.json$');

extension AutoBackupDb on AppDatabase {
  Future<Directory> autoBackupDir() async {
    final d = Directory(p.join(p.dirname((await db).path), 'auto_backups'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Ghi một bản, kiểm tra đọc lại được, rồi xoá bớt bản cũ (giữ [keep]).
  /// Ném lỗi nếu không ghi / kiểm tra được (bản cũ giữ nguyên).
  Future<AutoBackupFile> writeAutoBackup(DateTime now, {int keep = autoBackupKeep}) async {
    final data = await exportAll(now: now);
    final dir = await autoBackupDir();
    String two(int n) => n.toString().padLeft(2, '0');
    final name = 'ReminderT_tu_dong_${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}.json';
    final tmp = File(p.join(dir.path, '$name.tmp'));
    await tmp.writeAsString(jsonEncode(data), flush: true);
    validateBackup(jsonDecode(await tmp.readAsString()), currentVersion: AppDatabase.version);
    final file = await tmp.rename(p.join(dir.path, name));
    final all = await listAutoBackups();
    for (final old in all.skip(keep)) {
      try {
        await File(old.path).delete();
      } catch (_) {}
    }
    return AutoBackupFile(file.path, now, await file.length());
  }

  /// Các bản tự động, mới nhất trước.
  Future<List<AutoBackupFile>> listAutoBackups() async {
    final dir = await autoBackupDir();
    final out = <AutoBackupFile>[];
    await for (final e in dir.list()) {
      if (e is! File) continue;
      final m = _name.firstMatch(p.basename(e.path));
      if (m == null) continue;
      final d = m.group(1)!, t = m.group(2)!;
      final at = DateTime(int.parse(d.substring(0, 4)), int.parse(d.substring(4, 6)), int.parse(d.substring(6, 8)),
          int.parse(t.substring(0, 2)), int.parse(t.substring(2, 4)));
      out.add(AutoBackupFile(e.path, at, await e.length()));
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }
}

// ---------------- CSV ----------------

String _cell(Object? v) {
  final s = v == null ? '' : '$v';
  if (s.contains(RegExp(r'[",\n\r;]'))) return '"${s.replaceAll('"', '""')}"';
  return s;
}

String _dt(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// CSV các việc (mở được bằng Excel / Google Sheets, có BOM UTF-8).
String tasksCsv(List<Task> tasks, List<TaskList> lists) {
  final listName = {for (final l in lists) l.id: l.name};
  final b = StringBuffer('﻿')
    ..writeln(['Tên việc', 'Mô tả', 'Bắt đầu', 'Hạn', 'Thời lượng (phút)', 'Ưu tiên', 'Nhãn', 'Danh sách', 'Trạng thái', 'Xong lúc']
        .map(_cell)
        .join(','));
  for (final t in tasks) {
    b.writeln([
      t.title,
      t.description,
      _dt(t.startAt),
      _dt(t.dueAt),
      t.durationMin > 0 ? t.durationMin : '',
      switch (t.priority) { Priority.high => 'Cao', Priority.medium => 'Vừa', Priority.low => 'Thấp' },
      t.tag,
      listName[t.listId] ?? '',
      t.deletedAt != null ? 'Thùng rác' : (t.done ? (t.skipped ? 'Bỏ qua' : 'Xong') : 'Chưa xong'),
      _dt(t.completedAt),
    ].map(_cell).join(','));
  }
  return b.toString();
}

/// CSV ghi chú. Ghi chú bí mật không được xuất.
String notesCsv(List<Note> notes) {
  final b = StringBuffer('﻿')..writeln(['Tiêu đề', 'Nội dung', 'Sổ', 'Nhãn', 'Ghim', 'Sửa lúc'].map(_cell).join(','));
  for (final n in notes.where((n) => !n.secret)) {
    b.writeln([n.title, n.content, n.notebook, n.tag, n.pinned ? 'Có' : '', _dt(n.updatedAt)].map(_cell).join(','));
  }
  return b.toString();
}
