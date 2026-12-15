/// Kiểm tra file sao lưu trước khi thay dữ liệu.
library;

import 'companion_models.dart';

const backupAppId = 'ReminderT';

/// File sao lưu không hợp lệ. [message] là câu tiếng Việt cho người dùng.
class BackupFormatException implements Exception {
  final String message;
  const BackupFormatException(this.message);
  @override
  String toString() => message;
}

/// Tóm tắt nội dung một file sao lưu hợp lệ.
class BackupSummary {
  final int version;
  final DateTime? exportedAt;
  final int tasks;
  final int openTasks;
  final int subtasks;
  final int notes;
  final int tags;
  final int habits;
  final int habitLogs;
  final int focusSessions;
  final int templates;
  final int lists;
  final int reviews;
  final int plants;
  final int pets;
  final int balance;
  final bool hasCompanion; // File có dữ liệu Góc đồng hành (bản 7 trở lên).

  const BackupSummary({
    this.pets = 0,
    this.balance = 0,
    this.hasCompanion = false,
    this.lists = 0,
    this.reviews = 0,
    this.plants = 0,
    this.habits = 0,
    this.habitLogs = 0,
    this.focusSessions = 0,
    this.templates = 0,
    required this.version,
    required this.exportedAt,
    required this.tasks,
    required this.openTasks,
    required this.subtasks,
    required this.notes,
    required this.tags,
  });
}

enum _T { int_, intOrNull, str, strOrNull, bool01, num_ }

const _schemas = <String, Map<String, _T>>{
  // Bản 8.
  'task_deps': {
    'task_id': _T.int_,
    'depends_on': _T.int_,
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
  },
  'note_images': {
    'id': _T.int_,
    'note_id': _T.int_,
    'file': _T.str,
    'width': _T.intOrNull,
    'height': _T.intOrNull,
    'position': _T.intOrNull,
    'created_at': _T.int_,
  },
  'plan_templates': {
    'id': _T.int_,
    'name': _T.str,
    'icon': _T.strOrNull,
    'items': _T.str,
    'created_at': _T.int_,
  },
  'countdowns': {
    'id': _T.int_,
    'name': _T.str,
    'icon': _T.strOrNull,
    'year': _T.intOrNull,
    'month': _T.int_,
    'day': _T.int_,
    'lunar': _T.intOrNull,
    'leap': _T.intOrNull,
    'yearly': _T.intOrNull,
    'remind': _T.strOrNull,
    'on_today': _T.intOrNull,
    'created_at': _T.int_,
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
  },
  'places': {
    'id': _T.int_,
    'name': _T.str,
    'lat': _T.num_,
    'lng': _T.num_,
    'radius': _T.intOrNull,
    'on_enter': _T.intOrNull,
    'on_exit': _T.intOrNull,
    'task_id': _T.intOrNull,
    'enabled': _T.intOrNull,
    'created_at': _T.int_,
  },
  'tasks': {
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
    'alarm': _T.intOrNull,
    'dep_remind': _T.intOrNull,
    'id': _T.int_,
    'title': _T.str,
    'description': _T.strOrNull,
    'due_at': _T.intOrNull,
    'priority': _T.intOrNull,
    'repeat_rule': _T.intOrNull,
    'done': _T.bool01,
    'tag': _T.strOrNull,
    'note_id': _T.intOrNull,
    'remind_before': _T.intOrNull,
    'completed_at': _T.intOrNull,
    'created_at': _T.int_,
    'repeat_anchor': _T.intOrNull,
    'snoozed_until': _T.intOrNull,
    'next_id': _T.intOrNull,
    'repeat_interval': _T.intOrNull,
    'repeat_weekdays': _T.intOrNull,
    'repeat_until': _T.intOrNull,
    'repeat_count': _T.intOrNull,
    'occurrence_index': _T.intOrNull,
    'occurrence_at': _T.intOrNull,
    'skipped': _T.intOrNull,
    'missed_count': _T.intOrNull,
    'version': _T.intOrNull,
    'duration_min': _T.intOrNull,
    'deleted_at': _T.intOrNull,
    'list_id': _T.intOrNull,
    'reminders': _T.strOrNull,
    'week_key': _T.intOrNull,
    'top_day': _T.intOrNull,
  },
  'subtasks': {
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
    'id': _T.int_,
    'task_id': _T.int_,
    'title': _T.str,
    'done': _T.bool01,
    'position': _T.intOrNull,
  },
  'notes': {
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
    'secret': _T.intOrNull,
    'cipher': _T.strOrNull,
    'id': _T.int_,
    'title': _T.str,
    'content': _T.strOrNull,
    'tag': _T.strOrNull,
    'pinned': _T.bool01,
    'updated_at': _T.int_,
    'color': _T.intOrNull,
    'notebook': _T.strOrNull,
  },
  'tags': {
    'id': _T.intOrNull,
    'name': _T.str,
    'color': _T.int_,
  },
  'templates': {
    'id': _T.int_,
    'name': _T.str,
    'title': _T.str,
    'description': _T.strOrNull,
    'priority': _T.intOrNull,
    'tag': _T.strOrNull,
    'remind_before': _T.intOrNull,
    'duration_min': _T.intOrNull,
    'checklist': _T.strOrNull,
    'icon': _T.strOrNull,
  },
  'habits': {
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
    'id': _T.int_,
    'name': _T.str,
    'icon': _T.strOrNull,
    'color': _T.int_,
    'kind': _T.intOrNull,
    'target': _T.intOrNull,
    'days_mask': _T.intOrNull,
    'reminder_minute': _T.intOrNull,
    'paused': _T.intOrNull,
    'created_at': _T.int_,
  },
  'habit_logs': {
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
    'id': _T.intOrNull,
    'habit_id': _T.int_,
    'day': _T.int_,
    'value': _T.int_,
  },
  'focus_sessions': {
    'id': _T.intOrNull,
    'task_id': _T.intOrNull,
    'is_break': _T.intOrNull,
    'planned_sec': _T.int_,
    'actual_sec': _T.int_,
    'started_at': _T.int_,
    'ended_at': _T.int_,
    'completed': _T.intOrNull,
  },
  'lists': {
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
    'id': _T.int_,
    'name': _T.str,
    'icon': _T.strOrNull,
    'color': _T.int_,
    'description': _T.strOrNull,
    'archived': _T.intOrNull,
    'position': _T.intOrNull,
    'created_at': _T.int_,
  },
  'notebooks': {
    'name': _T.str,
    'icon': _T.strOrNull,
    'cover': _T.intOrNull,
  },
  'day_reviews': {
    'day': _T.int_,
    'note': _T.strOrNull,
    'done_count': _T.intOrNull,
    'created_at': _T.int_,
  },
  'garden': {
    'id': _T.int_,
    'kind': _T.str,
    'grown_min': _T.intOrNull,
    'goal_min': _T.int_,
    'planted_at': _T.int_,
    'completed_at': _T.intOrNull,
  },
  'pets': {
    'uid': _T.strOrNull,
    'changed_at': _T.intOrNull,
    'id': _T.int_,
    'species': _T.str,
    'name': _T.str,
    'coat': _T.str,
    'adopted_at': _T.int_,
    'growth': _T.intOrNull,
    'stage_seen': _T.intOrNull,
    'accessory': _T.strOrNull,
    'toy': _T.strOrNull,
    'room': _T.strOrNull,
    'plant': _T.strOrNull,
    'active': _T.intOrNull,
  },
  'pet_milestones': {
    'id': _T.intOrNull,
    'pet_id': _T.int_,
    'kind': _T.str,
    'at': _T.int_,
  },
  'wallet': {
    'id': _T.int_,
    'balance': _T.int_,
    'earned': _T.intOrNull,
  },
  'owned_items': {
    'item_id': _T.str,
    'qty': _T.int_,
    'acquired_at': _T.int_,
  },
  'reward_tx': {
    'id': _T.intOrNull,
    'source': _T.str,
    'source_key': _T.str,
    'day': _T.int_,
    'amount': _T.int_,
    'growth': _T.intOrNull,
    'pet_id': _T.intOrNull,
    'granted_at': _T.int_,
    'rules_version': _T.int_,
  },
};

/// Các cột bắt buộc phải có trong từng bảng.
const _required = <String, Set<String>>{
  'task_deps': {'task_id', 'depends_on'},
  'note_images': {'id', 'note_id', 'file', 'created_at'},
  'plan_templates': {'id', 'name', 'items', 'created_at'},
  'countdowns': {'id', 'name', 'month', 'day', 'created_at'},
  'places': {'id', 'name', 'lat', 'lng', 'created_at'},
  'tasks': {'id', 'title', 'done', 'created_at'},
  'subtasks': {'id', 'task_id', 'title', 'done'},
  'notes': {'id', 'title', 'pinned', 'updated_at'},
  'tags': {'name', 'color'},
  'templates': {'id', 'name', 'title'},
  'habits': {'id', 'name', 'color', 'created_at'},
  'habit_logs': {'habit_id', 'day', 'value'},
  'focus_sessions': {'planned_sec', 'actual_sec', 'started_at', 'ended_at'},
  'lists': {'id', 'name', 'color', 'created_at'},
  'notebooks': {'name'},
  'day_reviews': {'day', 'created_at'},
  'garden': {'id', 'kind', 'goal_min', 'planted_at'},
  'pets': {'id', 'species', 'name', 'coat', 'adopted_at'},
  'pet_milestones': {'pet_id', 'kind', 'at'},
  'wallet': {'id', 'balance'},
  'owned_items': {'item_id', 'qty', 'acquired_at'},
  'reward_tx': {'source', 'source_key', 'day', 'amount', 'granted_at', 'rules_version'},
};

/// Kiểm tra đầy đủ cấu trúc, kiểu dữ liệu và phiên bản. Ném
/// [BackupFormatException] với lời giải thích nếu không hợp lệ.
BackupSummary validateBackup(Object? data, {required int currentVersion}) {
  if (data is! Map) throw const BackupFormatException('Nội dung không phải là file sao lưu.');
  if (data['app'] != backupAppId) {
    throw const BackupFormatException('Đây không phải file sao lưu của ReminderT.');
  }
  final v = data['version'];
  if (v is! int || v < 1) throw const BackupFormatException('File thiếu thông tin phiên bản.');
  if (v > currentVersion) {
    throw const BackupFormatException('File được tạo bởi phiên bản ReminderT mới hơn. Hãy cập nhật app trước.');
  }
  DateTime? exportedAt;
  final rawDate = data['exported_at'];
  if (rawDate != null) {
    if (rawDate is! String || DateTime.tryParse(rawDate) == null) {
      throw const BackupFormatException('Ngày sao lưu trong file không hợp lệ.');
    }
    exportedAt = DateTime.parse(rawDate);
  }
  final counts = <String, int>{};
  final ids = <String, Set<int>>{};
  for (final table in _schemas.keys) {
    final rows = data[table];
    if (rows == null) {
      // File rất cũ (phiên bản 1) chưa có bảng việc con / nhãn.
      if (table == 'tasks' || table == 'notes') {
        throw BackupFormatException('File thiếu phần ${_tableName(table)}.');
      }
      counts[table] = 0;
      continue;
    }
    if (rows is! List) throw BackupFormatException('Phần ${_tableName(table)} không đúng định dạng.');
    final schema = _schemas[table]!;
    final seen = <int>{};
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (row is! Map) {
        throw BackupFormatException('Mục ${i + 1} trong phần ${_tableName(table)} không đúng định dạng.');
      }
      for (final col in _required[table]!) {
        if (!row.containsKey(col)) {
          throw BackupFormatException('Mục ${i + 1} trong phần ${_tableName(table)} thiếu thông tin "$col".');
        }
      }
      for (final entry in row.entries) {
        final type = schema[entry.key];
        if (type == null) {
          throw BackupFormatException('Phần ${_tableName(table)} có thông tin lạ "${entry.key}".');
        }
        if (!_ok(type, entry.value)) {
          throw BackupFormatException(
              'Mục ${i + 1} trong phần ${_tableName(table)}: "${entry.key}" sai kiểu dữ liệu.');
        }
      }
      final id = row['id'];
      if (id is int && !seen.add(id)) {
        throw BackupFormatException('Phần ${_tableName(table)} có mục trùng mã số $id.');
      }
    }
    counts[table] = rows.length;
    ids[table] = seen;
  }
  // Nhật ký thói quen phải thuộc một thói quen có trong file.
  for (final row in (data['habit_logs'] as List? ?? const [])) {
    if (!(ids['habits'] ?? const <int>{}).contains((row as Map)['habit_id'])) {
      throw const BackupFormatException('Có nhật ký thói quen không thuộc thói quen nào trong file.');
    }
  }
  // Việc con phải thuộc một việc có trong file.
  for (final row in (data['subtasks'] as List? ?? const [])) {
    if (!ids['tasks']!.contains((row as Map)['task_id'])) {
      throw const BackupFormatException('Có việc con không thuộc việc nào trong file.');
    }
  }
  _validateV8(data, ids);
  final companion = _validateCompanion(data, ids);
  final openTasks =
      (data['tasks'] as List).where((r) => (r as Map)['done'] == 0 && r['deleted_at'] == null).length;
  return BackupSummary(
    version: v,
    exportedAt: exportedAt,
    tasks: counts['tasks']!,
    openTasks: openTasks,
    subtasks: counts['subtasks']!,
    notes: counts['notes']!,
    tags: counts['tags']!,
    habits: counts['habits']!,
    habitLogs: counts['habit_logs']!,
    focusSessions: counts['focus_sessions']!,
    templates: counts['templates']!,
    lists: counts['lists']!,
    reviews: counts['day_reviews']!,
    plants: counts['garden']!,
    pets: counts['pets']!,
    balance: companion.balance,
    hasCompanion: companion.present,
  );
}

/// Kiểm tra dữ liệu Góc đồng hành: mã vật phẩm, giới hạn số, quan hệ.
({bool present, int balance}) _validateCompanion(Map data, Map<String, Set<int>> ids) {
  const tables = ['pets', 'pet_milestones', 'wallet', 'owned_items', 'reward_tx'];
  final present = tables.where((t) => data[t] != null).toList();
  if (present.isEmpty) return (present: false, balance: 0);
  if (present.length != tables.length) {
    throw const BackupFormatException('Phần Góc đồng hành trong file không đầy đủ.');
  }
  Never bad(String msg) => throw BackupFormatException(msg);
  bool inRange(Object? v, int lo, int hi) => v is int && v >= lo && v <= hi;

  final wallet = data['wallet'] as List;
  if (wallet.length != 1) bad('Ví Hạt nắng trong file không hợp lệ.');
  final w = wallet.first as Map;
  if (w['id'] != 1 || !inRange(w['balance'], 0, RewardRules.maxBalance)) bad('Số dư Hạt nắng trong file không hợp lệ.');
  if (w['earned'] != null && !inRange(w['earned'], 0, 1 << 40)) bad('Số Hạt nắng đã nhận trong file không hợp lệ.');

  final pets = data['pets'] as List;
  if (pets.length > 20) bad('File có quá nhiều thú cưng.');
  for (final raw in pets) {
    final p = raw as Map;
    final sp = speciesById(p['species'] as String);
    if (sp == null) bad('File có loài thú chưa được hỗ trợ.');
    if (cleanPetName(p['name'] as String) == null) bad('Tên thú cưng trong file không hợp lệ.');
    if (!allCoats.any((c) => c.id == p['coat'])) bad('Màu lông trong file không hợp lệ.');
    if (p['growth'] != null && !inRange(p['growth'], 0, RewardRules.maxGrowth)) bad('Điểm phát triển trong file không hợp lệ.');
    if (p['stage_seen'] != null && !inRange(p['stage_seen'], 0, 5)) bad('Giai đoạn thú cưng trong file không hợp lệ.');
    for (final (col, cat) in const [
      ('accessory', ItemCategory.accessory),
      ('toy', ItemCategory.toy),
      ('room', ItemCategory.room),
      ('plant', ItemCategory.plant),
    ]) {
      final v = p[col];
      if (v == null || v == '') continue;
      final item = itemById(v as String);
      if (item == null || item.category != cat) bad('Thú cưng trong file dùng vật phẩm không hợp lệ.');
    }
  }
  final petIds = ids['pets'] ?? const <int>{};
  final seenMs = <String>{};
  for (final raw in data['pet_milestones'] as List) {
    final m = raw as Map;
    if (!petIds.contains(m['pet_id'])) bad('Có cột mốc không thuộc thú cưng nào trong file.');
    if (!PetMilestone.kinds.contains(m['kind'])) bad('Cột mốc trong file không hợp lệ.');
    if (!seenMs.add('${m['pet_id']}/${m['kind']}')) bad('Cột mốc trong file bị trùng.');
  }
  final seenItems = <String>{};
  for (final raw in data['owned_items'] as List) {
    final o = raw as Map;
    final item = itemById(o['item_id'] as String);
    if (item == null) bad('File có vật phẩm không rõ: "${o['item_id']}".');
    if (!seenItems.add(item.id)) bad('Vật phẩm trong file bị trùng.');
    if (!inRange(o['qty'], 0, item.consumable ? 999 : 1)) bad('Số lượng vật phẩm trong file không hợp lệ.');
  }
  final seenTx = <String>{};
  for (final raw in data['reward_tx'] as List) {
    final t = raw as Map;
    if (RewardSourceKey.parse(t['source'] as String) == null) bad('Giao dịch Hạt nắng trong file không hợp lệ.');
    if (!inRange(t['amount'], -RewardRules.maxBalance, RewardRules.maxBalance)) bad('Giao dịch Hạt nắng trong file không hợp lệ.');
    if (t['growth'] != null && !inRange(t['growth'], 0, RewardRules.maxGrowth)) bad('Giao dịch Hạt nắng trong file không hợp lệ.');
    if (!seenTx.add('${t['source']}/${t['source_key']}')) bad('File có giao dịch Hạt nắng bị trùng.');
  }
  return (present: true, balance: w['balance'] as int);
}

/// Tên tệp ảnh an toàn (không chứa đường dẫn).
final _safeFile = RegExp(r'^[A-Za-z0-9_\-]{1,80}\.(jpg|jpeg|png|webp)$');
bool isSafeImageName(String f) => _safeFile.hasMatch(f);

/// Kiểm tra quan hệ và giới hạn của dữ liệu bản 8.
void _validateV8(Map data, Map<String, Set<int>> ids) {
  Never bad(String msg) => throw BackupFormatException(msg);
  final taskIds = ids['tasks'] ?? const <int>{};
  for (final raw in data['task_deps'] as List? ?? const []) {
    final d = raw as Map;
    if (!taskIds.contains(d['task_id']) || !taskIds.contains(d['depends_on']) || d['task_id'] == d['depends_on']) {
      bad('Có liên kết "chờ việc" không hợp lệ trong file.');
    }
  }
  final noteIds = ids['notes'] ?? const <int>{};
  final files = data['note_image_files'];
  if (files != null && files is! Map) bad('Phần ảnh ghi chú không đúng định dạng.');
  for (final raw in data['note_images'] as List? ?? const []) {
    final m = raw as Map;
    if (!noteIds.contains(m['note_id'])) bad('Có ảnh không thuộc ghi chú nào trong file.');
    final f = m['file'] as String;
    if (!isSafeImageName(f)) bad('Tên ảnh trong file không hợp lệ.');
    if (files is Map && files[f] is! String) bad('File sao lưu thiếu dữ liệu ảnh "$f".');
  }
  final secrets = (data['notes'] as List? ?? const []).where((n) => (n as Map)['secret'] == 1).length;
  final v = data['vault'];
  if (secrets > 0 && (v is! Map || v['wrapped'] is! String || v['salt'] is! String || v['iter'] is! int || v['check'] is! String)) {
    bad('File có ghi chú bí mật nhưng thiếu khoá mã hoá.');
  }
  for (final raw in data['countdowns'] as List? ?? const []) {
    final c = raw as Map;
    final m = c['month'] as int, d = c['day'] as int;
    if (m < 1 || m > 12 || d < 1 || d > 31) bad('Ngày của sự kiện đếm ngược không hợp lệ.');
  }
  for (final raw in data['places'] as List? ?? const []) {
    final p = raw as Map;
    final lat = p['lat'] as num, lng = p['lng'] as num;
    if (lat.abs() > 90 || lng.abs() > 180) bad('Toạ độ địa điểm trong file không hợp lệ.');
  }
}

bool _ok(_T type, Object? v) => switch (type) {
      _T.int_ => v is int,
      _T.intOrNull => v == null || v is int,
      _T.str => v is String,
      _T.strOrNull => v == null || v is String,
      _T.bool01 => v == 0 || v == 1,
      _T.num_ => v is num,
    };

String _tableName(String t) => switch (t) {
      'tasks' => 'việc',
      'subtasks' => 'việc con',
      'notes' => 'ghi chú',
      'tags' => 'nhãn',
      'templates' => 'mẫu công việc',
      'habits' => 'thói quen',
      'habit_logs' => 'nhật ký thói quen',
      'focus_sessions' => 'phiên tập trung',
      'lists' => 'danh sách',
      'notebooks' => 'sổ ghi chú',
      'day_reviews' => 'tổng kết ngày',
      'garden' => 'khu vườn',
      'pets' => 'thú cưng',
      'pet_milestones' => 'cột mốc thú cưng',
      'wallet' => 'ví Hạt nắng',
      'owned_items' => 'vật phẩm',
      'reward_tx' => 'giao dịch Hạt nắng',
      'task_deps' => 'việc phụ thuộc',
      'note_images' => 'ảnh ghi chú',
      'plan_templates' => 'mẫu kế hoạch',
      'countdowns' => 'đếm ngược',
      'places' => 'địa điểm',
      _ => t,
    };
