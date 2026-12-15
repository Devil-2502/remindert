import 'models.dart';
import 'planner_models.dart';

enum StatsPeriod { week, month }

/// Khoảng [start, end) của tuần (thứ Hai → hết Chủ nhật) hoặc tháng chứa [day],
/// lùi [offset] kỳ (0 = kỳ này, -1 = kỳ trước).
(DateTime, DateTime) periodRange(StatsPeriod p, DateTime day, {int offset = 0}) {
  final d = DateTime(day.year, day.month, day.day);
  if (p == StatsPeriod.week) {
    final start = DateTime(d.year, d.month, d.day - (d.weekday - 1) + 7 * offset);
    return (start, DateTime(start.year, start.month, start.day + 7));
  }
  final start = DateTime(d.year, d.month + offset, 1);
  return (start, DateTime(start.year, start.month + 1, 1));
}

/// Số liệu một tuần / một tháng. Không có chuỗi ngày, không có "thất bại".
class PeriodStats {
  final DateTime start;
  final DateTime end;
  final List<int> donePerDay; // Mỗi ngày trong kỳ.
  final int tasksDone;
  final int focusMin;
  final int habitScheduled; // Số lượt thói quen theo lịch (tới hôm nay).
  final int habitDoneScheduled; // Đạt mục tiêu vào ngày theo lịch.
  final int habitExtra; // Đạt mục tiêu vào ngày không theo lịch (làm thêm).
  final int? bestHour; // Giờ hoàn thành nhiều việc nhất (0–23).
  final int activeDays; // Số ngày có ít nhất một việc xong hoặc phút tập trung.

  const PeriodStats({
    required this.start,
    required this.end,
    required this.donePerDay,
    required this.tasksDone,
    required this.focusMin,
    required this.habitScheduled,
    required this.habitDoneScheduled,
    required this.habitExtra,
    required this.bestHour,
    required this.activeDays,
  });

  double? get habitRate => habitScheduled == 0 ? null : habitDoneScheduled / habitScheduled;

  factory PeriodStats.compute({
    required DateTime start,
    required DateTime end,
    required DateTime now,
    required List<Task> tasks,
    required List<Habit> habits,
    required Map<int, Map<int, int>> habitLogs,
    required List<FocusSession> focus,
  }) {
    final days = end.difference(start).inHours ~/ 24;
    final perDay = List<int>.filled(days, 0);
    final focusPerDay = List<int>.filled(days, 0);
    final hours = List<int>.filled(24, 0);
    var done = 0;
    int idx(DateTime t) => DateTime(t.year, t.month, t.day).difference(start).inHours ~/ 24;
    for (final t in tasks) {
      final c = t.completedAt;
      if (!t.done || t.skipped || c == null) continue;
      if (c.isBefore(start) || !c.isBefore(end)) continue;
      done++;
      perDay[idx(c)]++;
      hours[c.hour]++;
    }
    var focusSec = 0;
    for (final f in focus) {
      if (f.isBreak || f.startedAt.isBefore(start) || !f.startedAt.isBefore(end)) continue;
      focusSec += f.actualSec;
      focusPerDay[idx(f.startedAt)] += f.actualSec;
    }
    var sched = 0, schedDone = 0, extra = 0;
    final today = DateTime(now.year, now.month, now.day);
    for (final h in habits) {
      final logs = habitLogs[h.id] ?? const {};
      final created = DateTime(h.createdAt.year, h.createdAt.month, h.createdAt.day);
      for (var i = 0; i < days; i++) {
        final d = DateTime(start.year, start.month, start.day + i);
        if (d.isAfter(today) || d.isBefore(created)) continue;
        final ok = (logs[dayKey(d)] ?? 0) >= h.target;
        if (h.scheduledOn(d) && !h.paused) {
          sched++;
          if (ok) schedDone++;
        } else if (ok) {
          extra++;
        }
      }
    }
    int? best;
    for (var h = 0; h < 24; h++) {
      if (hours[h] > 0 && (best == null || hours[h] > hours[best])) best = h;
    }
    var active = 0;
    for (var i = 0; i < days; i++) {
      if (perDay[i] > 0 || focusPerDay[i] >= 60) active++;
    }
    return PeriodStats(
      start: start,
      end: end,
      donePerDay: perDay,
      tasksDone: done,
      focusMin: focusSec ~/ 60,
      habitScheduled: sched,
      habitDoneScheduled: schedDone,
      habitExtra: extra,
      bestHour: best,
      activeDays: active,
    );
  }

  /// Câu mô tả biểu đồ cho trình đọc màn hình và người đọc nhanh.
  String describeChart(String periodName) {
    if (tasksDone == 0) return 'Chưa có việc nào xong trong $periodName.';
    var maxI = 0;
    for (var i = 1; i < donePerDay.length; i++) {
      if (donePerDay[i] > donePerDay[maxI]) maxI = i;
    }
    final d = DateTime(start.year, start.month, start.day + maxI);
    return '$tasksDone việc xong trong $periodName, nhiều nhất vào ngày ${d.day}/${d.month} với ${donePerDay[maxI]} việc.';
  }

  /// Vài lời nhận xét tích cực, không so sánh gây áp lực.
  List<String> comments(PeriodStats? previous, String periodName) {
    final out = <String>[];
    if (tasksDone > 0) {
      if (previous != null && tasksDone > previous.tasksDone && previous.tasksDone > 0) {
        out.add('Bạn xong nhiều hơn ${periodName == 'tuần này' ? 'tuần trước' : 'tháng trước'} ${tasksDone - previous.tasksDone} việc. Giỏi lắm!');
      } else {
        out.add('Bạn đã xong $tasksDone việc. Mỗi việc nhỏ đều đáng kể.');
      }
    }
    if (bestHour != null) out.add('Bạn hay làm xong việc nhất vào khoảng $bestHour–${bestHour! + 1} giờ. Thử xếp việc khó vào khung này nhé.');
    if (focusMin >= 25) out.add('$focusMin phút tập trung, tương đương ${(focusMin / 25).floor()} phiên 25 phút.');
    final r = habitRate;
    if (r != null && r >= .7) out.add('Thói quen giữ được ${(r * 100).round()}% số ngày theo lịch. Rất đều đặn.');
    if (habitExtra > 0) out.add('Bạn còn làm thêm thói quen $habitExtra lần ngoài lịch.');
    if (out.isEmpty) out.add('Kỳ này nhẹ nhàng. Nghỉ ngơi cũng là một phần của kế hoạch.');
    return out;
  }
}
