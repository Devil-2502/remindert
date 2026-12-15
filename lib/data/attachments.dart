import 'backup_format.dart' show BackupFormatException;

/// 5.4: tệp đính kèm của việc (ảnh, tệp bất kỳ, ghi âm).
/// Tệp nằm trong thư mục `attachments` cạnh cơ sở dữ liệu; bảng
/// `task_attachments` được tạo khi mở DB (không đổi phiên bản DB).
enum AttachKind { image, file, audio }

AttachKind attachKindOf(String? s) =>
    AttachKind.values.firstWhere((k) => k.name == s, orElse: () => AttachKind.file);

class TaskAttachment {
  const TaskAttachment({
    required this.id,
    required this.taskId,
    required this.kind,
    required this.file,
    required this.name,
    this.size = 0,
    this.durationMs = 0,
    this.createdAt = 0,
  });
  final int id;
  final int taskId;
  final AttachKind kind;
  final String file; // Tên tệp trên máy (an toàn, không chứa đường dẫn).
  final String name; // Tên hiển thị (tên gốc).
  final int size;
  final int durationMs;
  final int createdAt;

  factory TaskAttachment.fromMap(Map<String, Object?> m) => TaskAttachment(
        id: m['id'] as int,
        taskId: m['task_id'] as int,
        kind: attachKindOf(m['kind'] as String?),
        file: m['file'] as String,
        name: (m['name'] as String?) ?? '',
        size: (m['size'] as int?) ?? 0,
        durationMs: (m['duration_ms'] as int?) ?? 0,
        createdAt: (m['created_at'] as int?) ?? 0,
      );

  String get ext => extOf(file);
}

const createAttachmentsTable = '''
  CREATE TABLE IF NOT EXISTS task_attachments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    task_id INTEGER NOT NULL,
    kind TEXT NOT NULL DEFAULT 'file',
    file TEXT NOT NULL,
    name TEXT NOT NULL DEFAULT '',
    size INTEGER NOT NULL DEFAULT 0,
    duration_ms INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL DEFAULT 0
  )''';

/// Tối đa mỗi tệp đính kèm (20 MB) và số tệp mỗi việc.
const maxAttachmentBytes = 20 * 1024 * 1024;
const maxAttachmentsPerTask = 12;

/// Tổng dung lượng tệp đính kèm được kèm trong bản sao lưu ra file / lên Drive.
/// Bản tự động trên máy và bản dự phòng trước khi khôi phục không kèm tệp.
const backupAttachBudget = 50 * 1024 * 1024;

/// Số ngày tệp đính kèm không còn dùng nằm trong thùng rác trước khi bị xoá.
const attachmentTrashDays = 7;

final _safeAttach = RegExp(r'^att_[A-Za-z0-9_\-]{1,80}\.[a-z0-9]{1,8}$');
bool isSafeAttachmentName(String f) => _safeAttach.hasMatch(f);

/// Phần mở rộng (chữ thường, chỉ chữ số) của tên tệp; rỗng nếu không có.
String extOf(String name) {
  final i = name.lastIndexOf('.');
  if (i < 0 || i == name.length - 1) return '';
  final e = name.substring(i + 1).toLowerCase();
  return RegExp(r'^[a-z0-9]{1,8}$').hasMatch(e) ? e : '';
}

/// Tên tệp lưu trên máy cho một tệp đính kèm mới.
String attachmentFileName(String original, int ms, String uid, {String fallbackExt = 'bin'}) {
  final e = extOf(original);
  return 'att_${ms}_$uid.${e.isEmpty ? fallbackExt : e}';
}

const imageExts = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic'};
const audioExts = {'m4a', 'aac', 'mp3', 'wav', 'ogg', 'opus'};

AttachKind guessKind(String name) {
  final e = extOf(name);
  if (imageExts.contains(e)) return AttachKind.image;
  if (audioExts.contains(e)) return AttachKind.audio;
  return AttachKind.file;
}

/// "1,2 MB", "340 KB".
String formatBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).round()} KB';
  final mb = b / (1024 * 1024);
  return '${mb.toStringAsFixed(mb < 10 ? 1 : 0).replaceAll('.', ',')} MB';
}

/// "0:07", "2:15".
String formatClip(int ms) {
  final s = (ms / 1000).round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Kiểm tra phần đính kèm trong file sao lưu. File cũ không có thì bỏ qua.
void validateAttachments(Map data, Set<int> taskIds) {
  Never bad(String m) => throw BackupFormatException(m);
  final rows = data['task_attachments'] ?? const [];
  if (rows is! List) bad('Phần đính kèm trong file không hợp lệ.');
  for (final r in rows) {
    if (r is! Map || r['task_id'] is! int || r['file'] is! String) bad('Phần đính kèm trong file không hợp lệ.');
    if (!taskIds.contains(r['task_id'])) bad('Có tệp đính kèm thuộc việc không có trong file.');
    if (!isSafeAttachmentName(r['file'] as String)) bad('Tên tệp đính kèm trong file không hợp lệ.');
  }
  final files = data['task_attachment_files'];
  if (files != null) {
    if (files is! Map) bad('Phần đính kèm trong file không hợp lệ.');
    for (final e in files.entries) {
      if (e.key is! String || !isSafeAttachmentName(e.key as String) || e.value is! String) {
        bad('Tên tệp đính kèm trong file không hợp lệ.');
      }
    }
  }
}
