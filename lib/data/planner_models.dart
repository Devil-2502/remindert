import 'dart:convert';

import 'models.dart';

/// Màu chủ đạo mặc định (xanh tím).
const brandSeed = 0xFF5B4BDB;

/// Khoá ngày dạng số yyyymmdd theo giờ địa phương (không phụ thuộc giờ trong ngày,
/// nên đổi múi giờ / qua nửa đêm không làm lệch ngày đã ghi).
int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;
DateTime dayFromKey(int k) => DateTime(k ~/ 10000, (k ~/ 100) % 100, k % 100);
DateTime startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime startOfWeek(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// Mẫu công việc: điền sẵn tên, mô tả, ưu tiên, nhãn, nhắc trước, thời lượng, checklist.
class TaskTemplate {
  final int? id; // null = mẫu có sẵn.
  final String name;
  final String title;
  final String description;
  final Priority priority;
  final String tag;
  final int remindBefore;
  final int durationMin;
  final List<String> checklist;
  final String icon; // Tên biểu tượng (xem ui/icons.dart).

  const TaskTemplate({
    this.id,
    required this.name,
    required this.title,
    this.description = '',
    this.priority = Priority.medium,
    this.tag = '',
    this.remindBefore = 0,
    this.durationMin = 0,
    this.checklist = const [],
    this.icon = 'task',
  });

  bool get builtIn => id == null;

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'title': title,
        'description': description,
        'priority': priority.index,
        'tag': tag,
        'remind_before': remindBefore,
        'duration_min': durationMin,
        'checklist': jsonEncode(checklist),
        'icon': icon,
      };

  factory TaskTemplate.fromMap(Map<String, Object?> m) {
    List<String> list = const [];
    try {
      final raw = jsonDecode((m['checklist'] as String?) ?? '[]');
      if (raw is List) list = raw.whereType<String>().toList();
    } catch (_) {}
    return TaskTemplate(
      id: m['id'] as int?,
      name: m['name'] as String,
      title: m['title'] as String,
      description: (m['description'] as String?) ?? '',
      priority: Priority.values[((m['priority'] as int?) ?? 1).clamp(0, 2)],
      tag: (m['tag'] as String?) ?? '',
      remindBefore: (m['remind_before'] as int?) ?? 0,
      durationMin: (m['duration_min'] as int?) ?? 0,
      checklist: list,
      icon: (m['icon'] as String?) ?? 'task',
    );
  }

  /// Tạo mẫu từ một việc có sẵn.
  factory TaskTemplate.fromTask(Task t, List<Subtask> subs, String name) => TaskTemplate(
        name: name,
        title: t.title,
        description: t.description,
        priority: t.priority,
        tag: t.tag,
        remindBefore: t.remindBefore,
        durationMin: t.durationMin,
        checklist: [for (final s in subs) s.title],
      );
}

/// Mẫu có sẵn cho học tập, thanh toán, đi chợ, tập luyện.
const builtInTemplates = [
  TaskTemplate(
    name: 'Học tập',
    title: 'Ôn bài',
    priority: Priority.high,
    remindBefore: 15,
    durationMin: 60,
    checklist: ['Đọc lại ghi chép', 'Làm bài tập', 'Ghi câu hỏi cần hỏi'],
    icon: 'school',
  ),
  TaskTemplate(
    name: 'Thanh toán',
    title: 'Thanh toán hoá đơn',
    priority: Priority.high,
    remindBefore: 1440,
    checklist: ['Kiểm tra số tiền', 'Chuyển khoản', 'Lưu biên lai'],
    icon: 'payments',
  ),
  TaskTemplate(
    name: 'Đi chợ',
    title: 'Đi chợ',
    remindBefore: 30,
    durationMin: 45,
    checklist: ['Rau', 'Thịt / cá', 'Trứng', 'Sữa'],
    icon: 'cart',
  ),
  TaskTemplate(
    name: 'Tập luyện',
    title: 'Tập thể dục',
    remindBefore: 15,
    durationMin: 30,
    checklist: ['Khởi động 5 phút', 'Bài chính', 'Giãn cơ'],
    icon: 'fitness',
  ),
];

/// Cách tính hoàn thành của thói quen.
enum HabitKind { count, minutes }

/// Một thói quen. [daysMask]: các thứ cần làm (thứ Hai = 1 … Chủ nhật = 64).
class Habit {
  final int? id;
  final String name;
  final String icon;
  final int color; // ARGB.
  final HabitKind kind;
  final int target; // Số lần hoặc số phút mỗi ngày (≥ 1).
  final int daysMask;
  final int? reminderMinute; // Giờ nhắc trong ngày tính bằng phút; null = không nhắc.
  final bool paused;
  final DateTime createdAt;

  const Habit({
    this.id,
    required this.name,
    this.icon = 'spa',
    this.color = 0xFF5B4BDB,
    this.kind = HabitKind.count,
    this.target = 1,
    this.daysMask = 0x7F,
    this.reminderMinute,
    this.paused = false,
    required this.createdAt,
  });

  bool scheduledOn(DateTime d) => daysMask & (1 << (d.weekday - 1)) != 0;

  Habit copyWith({
    int? id,
    String? name,
    String? icon,
    int? color,
    HabitKind? kind,
    int? target,
    int? daysMask,
    int? reminderMinute,
    bool clearReminder = false,
    bool? paused,
  }) =>
      Habit(
        id: id ?? this.id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        color: color ?? this.color,
        kind: kind ?? this.kind,
        target: target ?? this.target,
        daysMask: daysMask ?? this.daysMask,
        reminderMinute: clearReminder ? null : (reminderMinute ?? this.reminderMinute),
        paused: paused ?? this.paused,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'color': color,
        'kind': kind.index,
        'target': target,
        'days_mask': daysMask,
        'reminder_minute': reminderMinute,
        'paused': paused ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Habit.fromMap(Map<String, Object?> m) => Habit(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: (m['icon'] as String?) ?? 'spa',
        color: (m['color'] as int?) ?? 0xFF5B4BDB,
        kind: HabitKind.values[((m['kind'] as int?) ?? 0).clamp(0, 1)],
        target: ((m['target'] as int?) ?? 1).clamp(1, 100000),
        daysMask: (m['days_mask'] as int?) ?? 0x7F,
        reminderMinute: m['reminder_minute'] as int?,
        paused: (m['paused'] as int?) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );
}

/// Thống kê một thói quen tại một ngày. Ngày theo lịch và ngày làm thêm
/// (ngày nghỉ nhưng vẫn làm) được tính riêng, nên không có tỷ lệ kiểu "3/2".
class HabitStats {
  final int today; // Giá trị đã ghi hôm nay.
  final bool doneToday;
  final bool scheduledToday;
  final int streak; // Số ngày theo lịch liên tiếp đã đạt (ngày nghỉ không làm đứt chuỗi).
  final int weekDone; // Số ngày theo lịch đã đạt trong tuần này (≤ weekPlanned).
  final int weekPlanned; // Số ngày theo lịch trong tuần này.
  final int weekExtra; // Số ngày làm thêm (ngoài lịch) trong tuần này.
  final int monthDone; // Ngày theo lịch đã đạt trong 30 ngày qua.
  final int monthPlanned; // Ngày theo lịch trong 30 ngày qua (từ lúc tạo).
  final int monthExtra;

  const HabitStats({
    required this.today,
    required this.doneToday,
    this.scheduledToday = true,
    required this.streak,
    required this.weekDone,
    required this.weekPlanned,
    this.weekExtra = 0,
    this.monthDone = 0,
    this.monthPlanned = 0,
    this.monthExtra = 0,
  });

  /// Tỷ lệ hoàn thành 30 ngày theo lịch (0…1), null nếu chưa có ngày nào.
  double? get monthRate => monthPlanned == 0 ? null : monthDone / monthPlanned;

  /// [logs]: dayKey → giá trị đã ghi. Hôm nay chưa đạt không làm đứt chuỗi
  /// (người dùng còn thời gian trong ngày). Ngày không nằm trong lịch được bỏ qua.
  factory HabitStats.compute(Habit h, Map<int, int> logs, DateTime now) {
    final today = startOfDay(now);
    final created = startOfDay(h.createdAt);
    bool done(DateTime d) => (logs[dayKey(d)] ?? 0) >= h.target;
    final todayValue = logs[dayKey(today)] ?? 0;
    var streak = 0;
    var cursor = done(today) || !h.scheduledOn(today) ? today : DateTime(today.year, today.month, today.day - 1);
    for (var guard = 0; guard < 3660; guard++) {
      if (cursor.isBefore(created) && !done(cursor)) break;
      if (h.scheduledOn(cursor)) {
        if (!done(cursor)) break;
        streak++;
      }
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    (int, int, int) count(DateTime from, int days) {
      var planned = 0, ok = 0, extra = 0;
      for (var i = 0; i < days; i++) {
        final d = DateTime(from.year, from.month, from.day + i);
        if (d.isAfter(today)) break;
        final beforeCreated = d.isBefore(created);
        if (h.scheduledOn(d)) {
          if (!beforeCreated || done(d)) planned++;
          if (done(d)) ok++;
        } else if (done(d)) {
          extra++;
        }
      }
      return (planned, ok, extra);
    }

    final week = startOfWeek(today);
    var weekPlanned = 0;
    for (var i = 0; i < 7; i++) {
      if (h.scheduledOn(DateTime(week.year, week.month, week.day + i))) weekPlanned++;
    }
    final (_, weekDone, weekExtra) = count(week, 7);
    final (mPlanned, mDone, mExtra) = count(DateTime(today.year, today.month, today.day - 29), 30);
    return HabitStats(
      today: todayValue,
      doneToday: todayValue >= h.target,
      scheduledToday: h.scheduledOn(today),
      streak: streak,
      weekDone: weekDone,
      weekPlanned: weekPlanned,
      weekExtra: weekExtra,
      monthDone: mDone,
      monthPlanned: mPlanned,
      monthExtra: mExtra,
    );
  }

  /// "3/5 ngày theo lịch · 1 ngày làm thêm".
  String get weekLabel =>
      '$weekDone/$weekPlanned ngày theo lịch${weekExtra > 0 ? ' · $weekExtra ngày làm thêm' : ''}';
}

/// Một phiên tập trung đã kết thúc.
class FocusSession {
  final int? id;
  final int? taskId;
  final bool isBreak;
  final int plannedSec;
  final int actualSec;
  final DateTime startedAt;
  final DateTime endedAt;
  final bool completed; // Chạy hết thời lượng (không kết thúc sớm).

  const FocusSession({
    this.id,
    this.taskId,
    this.isBreak = false,
    required this.plannedSec,
    required this.actualSec,
    required this.startedAt,
    required this.endedAt,
    required this.completed,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'task_id': taskId,
        'is_break': isBreak ? 1 : 0,
        'planned_sec': plannedSec,
        'actual_sec': actualSec,
        'started_at': startedAt.millisecondsSinceEpoch,
        'ended_at': endedAt.millisecondsSinceEpoch,
        'completed': completed ? 1 : 0,
      };

  factory FocusSession.fromMap(Map<String, Object?> m) => FocusSession(
        id: m['id'] as int?,
        taskId: m['task_id'] as int?,
        isBreak: (m['is_break'] as int?) == 1,
        plannedSec: m['planned_sec'] as int,
        actualSec: m['actual_sec'] as int,
        startedAt: DateTime.fromMillisecondsSinceEpoch(m['started_at'] as int),
        endedAt: DateTime.fromMillisecondsSinceEpoch(m['ended_at'] as int),
        completed: (m['completed'] as int?) == 1,
      );
}

/// Phiên tập trung đang chạy hoặc tạm dừng. Thời gian luôn được tính lại từ
/// các mốc đã lưu, nên khoá máy / app chạy nền / mở lại app không làm sai giờ.
class FocusTimer {
  final int? taskId;
  final bool isBreak;
  final int plannedSec;
  final DateTime sessionStartedAt; // Lúc bắt đầu phiên (để ghi lịch sử).
  final DateTime? runningSince; // null = đang tạm dừng.
  final int elapsedBeforeSec; // Thời gian đã chạy trước lần tiếp tục gần nhất.

  const FocusTimer({
    this.taskId,
    this.isBreak = false,
    required this.plannedSec,
    required this.sessionStartedAt,
    this.runningSince,
    this.elapsedBeforeSec = 0,
  });

  factory FocusTimer.start(DateTime now, {int? taskId, bool isBreak = false, required int plannedSec}) =>
      FocusTimer(taskId: taskId, isBreak: isBreak, plannedSec: plannedSec, sessionStartedAt: now, runningSince: now);

  bool get running => runningSince != null;

  int elapsedSec(DateTime now) {
    var e = elapsedBeforeSec;
    if (runningSince != null) {
      final d = now.difference(runningSince!).inSeconds;
      if (d > 0) e += d; // Đồng hồ máy bị chỉnh lùi: không trừ thời gian.
    }
    return e.clamp(0, plannedSec);
  }

  int remainingSec(DateTime now) => plannedSec - elapsedSec(now);
  bool finished(DateTime now) => remainingSec(now) <= 0;

  /// Thời điểm hết giờ (chỉ khi đang chạy).
  DateTime? endsAt() => runningSince?.add(Duration(seconds: plannedSec - elapsedBeforeSec));

  FocusTimer pause(DateTime now) => running
      ? FocusTimer(
          taskId: taskId,
          isBreak: isBreak,
          plannedSec: plannedSec,
          sessionStartedAt: sessionStartedAt,
          elapsedBeforeSec: elapsedSec(now))
      : this;

  FocusTimer resume(DateTime now) => running
      ? this
      : FocusTimer(
          taskId: taskId,
          isBreak: isBreak,
          plannedSec: plannedSec,
          sessionStartedAt: sessionStartedAt,
          runningSince: now,
          elapsedBeforeSec: elapsedBeforeSec);

  /// Kết thúc phiên: ghi thời gian thực tế. Không tự đánh dấu việc là xong.
  FocusSession finish(DateTime now) {
    final actual = elapsedSec(now);
    final end = running && actual >= plannedSec ? endsAt()! : now;
    return FocusSession(
      taskId: taskId,
      isBreak: isBreak,
      plannedSec: plannedSec,
      actualSec: actual,
      startedAt: sessionStartedAt,
      endedAt: end.isBefore(sessionStartedAt) ? sessionStartedAt : end,
      completed: actual >= plannedSec,
    );
  }

  String toJson() => jsonEncode({
        'task_id': taskId,
        'is_break': isBreak,
        'planned_sec': plannedSec,
        'session_started_at': sessionStartedAt.millisecondsSinceEpoch,
        'running_since': runningSince?.millisecondsSinceEpoch,
        'elapsed_before_sec': elapsedBeforeSec,
      });

  /// Đọc lại trạng thái đã lưu; dữ liệu hỏng thì trả về null.
  static FocusTimer? tryParse(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      final planned = m['planned_sec'] as int;
      if (planned <= 0) return null;
      final running = m['running_since'] as int?;
      return FocusTimer(
        taskId: m['task_id'] as int?,
        isBreak: m['is_break'] == true,
        plannedSec: planned,
        sessionStartedAt: DateTime.fromMillisecondsSinceEpoch(m['session_started_at'] as int),
        runningSince: running == null ? null : DateTime.fromMillisecondsSinceEpoch(running),
        elapsedBeforeSec: ((m['elapsed_before_sec'] as int?) ?? 0).clamp(0, planned),
      );
    } catch (_) {
      return null;
    }
  }
}
