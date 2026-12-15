import 'backup_format.dart' show BackupFormatException;
import 'models.dart';

/// 5.4: nhắc theo ngữ cảnh: khi cắm sạc, hoặc khi điện thoại nối với một
/// thiết bị Bluetooth (xe, tai nghe). Mỗi việc có tối đa một ngữ cảnh.
/// Bảng `task_contexts` được tạo khi mở DB (không đổi phiên bản DB).
enum ContextKind { charge, bluetooth }

class ContextTrigger {
  const ContextTrigger({required this.taskId, required this.kind, this.device = '', this.deviceName = '', this.lastFired});
  final int taskId;
  final ContextKind kind;
  final String device; // Địa chỉ Bluetooth (AA:BB:...), rỗng với sạc.
  final String deviceName;
  final DateTime? lastFired;

  factory ContextTrigger.fromMap(Map<String, Object?> m) => ContextTrigger(
        taskId: m['task_id'] as int,
        kind: m['kind'] == 'bluetooth' ? ContextKind.bluetooth : ContextKind.charge,
        device: (m['device'] as String?) ?? '',
        deviceName: (m['device_name'] as String?) ?? '',
        lastFired: m['last_fired'] == null ? null : DateTime.fromMillisecondsSinceEpoch(m['last_fired'] as int),
      );

  Map<String, Object?> toMap() => {
        'task_id': taskId,
        'kind': kind.name,
        'device': device,
        'device_name': deviceName,
        'last_fired': lastFired?.millisecondsSinceEpoch,
      };

  ContextTrigger forTask(int id) =>
      ContextTrigger(taskId: id, kind: kind, device: device, deviceName: deviceName, lastFired: lastFired);

  /// Mô tả ngắn cho màn sửa việc / dòng việc.
  String get label => kind == ContextKind.charge
      ? 'Khi cắm sạc'
      : 'Khi nối ${deviceName.isEmpty ? 'Bluetooth' : deviceName}';

  /// Mã sự kiện phía Android gửi sang: 'charge' hoặc 'bt:<địa chỉ>'.
  String get event => kind == ContextKind.charge ? 'charge' : 'bt:${device.toUpperCase()}';

  bool sameAs(ContextTrigger? o) => o != null && o.kind == kind && o.device == device;
}

const createContextsTable = '''
  CREATE TABLE IF NOT EXISTS task_contexts (
    task_id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL DEFAULT 'charge',
    device TEXT NOT NULL DEFAULT '',
    device_name TEXT NOT NULL DEFAULT '',
    last_fired INTEGER
  )''';

/// Không nhắc lại cùng một việc trong khoảng này (cắm sạc nhiều lần, xe nối
/// đi nối lại).
const contextCooldown = Duration(hours: 3);

bool _openNow(Task t, DateTime now) =>
    !t.done && t.deletedAt == null && t.activeSnooze(now) == null;

/// Các việc cần nhắc khi có sự kiện [event] ('charge' / 'bt:<địa chỉ>').
List<(Task, ContextTrigger)> dueForEvent(
    Iterable<Task> tasks, Map<int, ContextTrigger> triggers, String event, DateTime now) {
  final ev = event.toUpperCase();
  final out = <(Task, ContextTrigger)>[];
  for (final t in tasks) {
    final c = triggers[t.id];
    if (c == null || c.event.toUpperCase() != ev || !_openNow(t, now)) continue;
    if (c.lastFired != null && now.difference(c.lastFired!) < contextCooldown) continue;
    out.add((t, c));
  }
  return out;
}

/// Phần Android cần theo dõi gì: có việc chờ sạc không, những thiết bị Bluetooth nào.
({bool charge, List<String> bluetooth}) watchSpec(Iterable<Task> tasks, Map<int, ContextTrigger> triggers) {
  var charge = false;
  final bt = <String>{};
  for (final t in tasks) {
    final c = triggers[t.id];
    if (c == null || t.done || t.deletedAt != null) continue;
    if (c.kind == ContextKind.charge) charge = true;
    if (c.kind == ContextKind.bluetooth && c.device.isNotEmpty) bt.add(c.device.toUpperCase());
  }
  return (charge: charge, bluetooth: bt.toList()..sort());
}

final _btAddr = RegExp(r'^[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}$');
bool isBluetoothAddress(String s) => _btAddr.hasMatch(s);

/// Kiểm tra phần ngữ cảnh trong file sao lưu. File cũ không có thì bỏ qua.
void validateContexts(Map data, Set<int> taskIds) {
  Never bad(String m) => throw BackupFormatException(m);
  final rows = data['task_contexts'] ?? const [];
  if (rows is! List) bad('Phần nhắc theo ngữ cảnh trong file không hợp lệ.');
  final seen = <int>{};
  for (final r in rows) {
    if (r is! Map || r['task_id'] is! int || (r['kind'] != 'charge' && r['kind'] != 'bluetooth')) {
      bad('Phần nhắc theo ngữ cảnh trong file không hợp lệ.');
    }
    if (!taskIds.contains(r['task_id']) || !seen.add(r['task_id'] as int)) {
      bad('Có nhắc theo ngữ cảnh thuộc việc không có trong file.');
    }
    final dev = r['device'];
    if (r['kind'] == 'bluetooth' && (dev is! String || !isBluetoothAddress(dev))) {
      bad('Địa chỉ Bluetooth trong file không hợp lệ.');
    }
  }
}
