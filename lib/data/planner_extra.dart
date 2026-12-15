/// Danh sách / dự án, thông tin sổ ghi chú, tổng kết ngày và khu vườn tập trung.
library;

import 'planner_models.dart' show dayKey, startOfWeek;

/// Danh sách / dự án (Học tập, Cá nhân, Công việc…). Một việc thuộc tối đa
/// một danh sách; nhãn là cơ chế riêng để đánh dấu chéo nhiều danh sách.
class TaskList {
  final int? id;
  final String name;
  final String icon; // Tên biểu tượng (xem ui/icons.dart).
  final int color; // ARGB.
  final String description;
  final bool archived;
  final int position;
  final DateTime createdAt;

  const TaskList({
    this.id,
    required this.name,
    this.icon = 'list',
    this.color = 0xFF5B4BDB,
    this.description = '',
    this.archived = false,
    this.position = 0,
    required this.createdAt,
  });

  TaskList copyWith({String? name, String? icon, int? color, String? description, bool? archived, int? position, int? id}) =>
      TaskList(
        id: id ?? this.id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        description: description ?? this.description,
        archived: archived ?? this.archived,
        position: position ?? this.position,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'color': color,
        'description': description,
        'archived': archived ? 1 : 0,
        'position': position,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory TaskList.fromMap(Map<String, Object?> m) => TaskList(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: (m['icon'] as String?) ?? 'list',
        color: (m['color'] as int?) ?? 0xFF5B4BDB,
        description: (m['description'] as String?) ?? '',
        archived: (m['archived'] as int?) == 1,
        position: (m['position'] as int?) ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

/// Danh sách gợi ý khi người dùng chưa có danh sách nào.
const suggestedLists = [
  ('Cá nhân', 'heart', 0xFFE8A0BF),
  ('Học tập', 'school', 0xFF7C6FE6),
  ('Công việc', 'work', 0xFF4FB59A),
];

/// Biểu tượng và ảnh bìa (họa tiết) của một sổ ghi chú.
class NotebookMeta {
  final String name;
  final String icon;
  final int cover; // 0 = không có ảnh bìa, 1… = họa tiết có sẵn.
  const NotebookMeta({required this.name, this.icon = 'book', this.cover = 0});

  Map<String, Object?> toMap() => {'name': name, 'icon': icon, 'cover': cover};
  factory NotebookMeta.fromMap(Map<String, Object?> m) =>
      NotebookMeta(name: m['name'] as String, icon: (m['icon'] as String?) ?? 'book', cover: (m['cover'] as int?) ?? 0);
}

/// Tổng kết một ngày: một dòng cảm nhận (không bắt buộc) và số việc đã xong.
class DayReview {
  final int day; // dayKey.
  final String note;
  final int doneCount;
  final DateTime createdAt;
  const DayReview({required this.day, this.note = '', this.doneCount = 0, required this.createdAt});

  Map<String, Object?> toMap() =>
      {'day': day, 'note': note, 'done_count': doneCount, 'created_at': createdAt.millisecondsSinceEpoch};
  factory DayReview.fromMap(Map<String, Object?> m) => DayReview(
        day: m['day'] as int,
        note: (m['note'] as String?) ?? '',
        doneCount: (m['done_count'] as int?) ?? 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

/// Một cây trong khu vườn tập trung. Cây chỉ lớn lên, không bao giờ héo
/// hay bị xoá khi người dùng nghỉ.
class GardenPlant {
  final int? id;
  final String kind;
  final int grownMin;
  final int goalMin;
  final DateTime plantedAt;
  final DateTime? completedAt;

  const GardenPlant({
    this.id,
    required this.kind,
    this.grownMin = 0,
    this.goalMin = plantGoalMinutes,
    required this.plantedAt,
    this.completedAt,
  });

  bool get grown => completedAt != null;
  double get progress => (grownMin / goalMin).clamp(0.0, 1.0);

  /// Giai đoạn 0…4: hạt, nảy mầm, cây non, cây lớn, ra hoa.
  int get stage => plantStage(grownMin, goalMin);

  Map<String, Object?> toMap() => {
        'id': id,
        'kind': kind,
        'grown_min': grownMin,
        'goal_min': goalMin,
        'planted_at': plantedAt.millisecondsSinceEpoch,
        'completed_at': completedAt?.millisecondsSinceEpoch,
      };

  factory GardenPlant.fromMap(Map<String, Object?> m) => GardenPlant(
        id: m['id'] as int?,
        kind: m['kind'] as String,
        grownMin: (m['grown_min'] as int?) ?? 0,
        goalMin: (m['goal_min'] as int?) ?? plantGoalMinutes,
        plantedAt: DateTime.fromMillisecondsSinceEpoch(m['planted_at'] as int),
        completedAt: m['completed_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(m['completed_at'] as int),
      );
}

/// Số phút tập trung để một cây lớn hẳn (khoảng 5 phiên 25 phút).
const plantGoalMinutes = 125;

int plantStage(int grown, int goal) {
  if (grown <= 0) return 0;
  if (grown >= goal) return 4;
  final r = grown / goal;
  if (r < 0.2) return 1;
  if (r < 0.6) return 2;
  return 3;
}

const plantStageNames = ['Hạt giống', 'Nảy mầm', 'Cây non', 'Cây lớn', 'Ra hoa'];

/// Loại cây: tên, số cây đã trồng xong cần có để mở khoá.
class PlantKind {
  final String id;
  final String name;
  final int unlockAt;
  final int leaf; // Màu lá.
  final int bloom; // Màu hoa.
  const PlantKind(this.id, this.name, this.unlockAt, this.leaf, this.bloom);
}

const plantKinds = [
  PlantKind('mam', 'Mầm xanh', 0, 0xFF4FB59A, 0xFFF6B48F),
  PlantKind('hoa', 'Hoa oải hương', 1, 0xFF5FA88A, 0xFFA898F0),
  PlantKind('dao', 'Cây đào nhỏ', 3, 0xFF6AAE84, 0xFFF29BB0),
];

PlantKind plantKind(String id) => plantKinds.firstWhere((k) => k.id == id, orElse: () => plantKinds.first);

/// Cộng [minutes] vào cây đang trồng; cây đầy thì sang cây mới (cùng loại).
/// Trả về danh sách cây sau khi cập nhật (thuần, để kiểm thử).
List<GardenPlant> growGarden(List<GardenPlant> plants, int minutes, {required String kind, required DateTime now}) {
  final out = [...plants];
  var left = minutes;
  while (left > 0) {
    final idx = out.indexWhere((p) => !p.grown);
    final cur = idx >= 0 ? out[idx] : GardenPlant(kind: kind, plantedAt: now);
    final room = cur.goalMin - cur.grownMin;
    final add = left < room ? left : room;
    final grown = cur.grownMin + add;
    final updated = GardenPlant(
      id: cur.id,
      kind: cur.kind,
      grownMin: grown,
      goalMin: cur.goalMin,
      plantedAt: cur.plantedAt,
      completedAt: grown >= cur.goalMin ? now : null,
    );
    if (idx >= 0) {
      out[idx] = updated;
    } else {
      out.add(updated);
    }
    left -= add;
  }
  return out;
}

/// Kế hoạch tuần: tổng thời lượng và số việc mỗi ngày, cảnh báo quá tải.
class DayLoad {
  final DateTime day;
  final int tasks;
  final int minutes;
  const DayLoad(this.day, this.tasks, this.minutes);

  /// Quá tải: hơn 8 giờ đã lên lịch hoặc hơn 8 việc.
  bool get overloaded => minutes > overloadMinutes || tasks > overloadTasks;
}

const overloadMinutes = 8 * 60;
const overloadTasks = 8;

int weekKeyOf(DateTime d) => dayKey(startOfWeek(d));
