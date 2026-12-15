import 'models.dart';
import 'planner_models.dart';

/// 5.4: thống kê sâu: bản đồ ngày làm việc, giờ hiệu quả theo thứ, tỉ lệ đúng
/// hạn, phân bố theo nhãn. Chỉ tính trên máy, không so với ai.

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

bool _counts(Task t) => t.done && !t.skipped && t.completedAt != null;

/// Bản đồ [weeks] tuần gần nhất (cột = tuần bắt đầu thứ Hai, hàng = thứ).
/// Giá trị mỗi ô = số việc xong + số phiên tập trung ≥ 10 phút trong ngày.
class Heatmap {
  Heatmap(this.firstMonday, this.weeks, this.values);
  final DateTime firstMonday;
  final int weeks;
  final List<int> values; // weeks * 7, theo cột.

  int at(int week, int weekday0) => values[week * 7 + weekday0];
  DateTime dayOf(int week, int weekday0) => DateTime(firstMonday.year, firstMonday.month, firstMonday.day + week * 7 + weekday0);
  int get max => values.fold(0, (a, b) => b > a ? b : a);
  int get activeDays => values.where((v) => v > 0).length;

  /// Mức 0–4 để tô màu (chia theo ngưỡng tương đối với ngày nhiều nhất).
  int level(int v) {
    if (v <= 0) return 0;
    final m = max;
    if (m <= 4) return v.clamp(1, 4);
    return (1 + (v - 1) * 4 ~/ m).clamp(1, 4);
  }
}

Heatmap buildHeatmap(Iterable<Task> tasks, Iterable<FocusSession> focus, DateTime now, {int weeks = 26}) {
  final today = _day(now);
  final thisMonday = DateTime(today.year, today.month, today.day - (today.weekday - 1));
  final first = DateTime(thisMonday.year, thisMonday.month, thisMonday.day - 7 * (weeks - 1));
  final values = List<int>.filled(weeks * 7, 0);
  void add(DateTime at) {
    final i = _day(at).difference(first).inHours ~/ 24;
    if (i >= 0 && i < values.length && !_day(at).isAfter(today)) values[i]++;
  }

  for (final t in tasks) {
    if (_counts(t)) add(t.completedAt!);
  }
  for (final f in focus) {
    if (!f.isBreak && f.actualSec >= 600) add(f.startedAt);
  }
  return Heatmap(first, weeks, values);
}

/// Số việc xong theo [thứ 0–6][giờ 0–23] trong [days] ngày gần nhất.
List<List<int>> hourByWeekday(Iterable<Task> tasks, DateTime now, {int days = 90}) {
  final from = _day(now).subtract(Duration(days: days - 1));
  final m = List.generate(7, (_) => List<int>.filled(24, 0));
  for (final t in tasks) {
    if (!_counts(t)) continue;
    final c = t.completedAt!;
    if (c.isBefore(from) || c.isAfter(now)) continue;
    m[c.weekday - 1][c.hour]++;
  }
  return m;
}

/// Khung giờ (3 tiếng) và thứ làm được nhiều việc nhất; null nếu chưa đủ dữ liệu (dưới 5 việc).
({int weekday, int fromHour, int total})? bestSlot(List<List<int>> m) {
  var total = 0;
  for (final r in m) {
    for (final v in r) {
      total += v;
    }
  }
  if (total < 5) return null;
  var best = (weekday: 0, fromHour: 0, total: -1);
  for (var d = 0; d < 7; d++) {
    for (var h = 0; h <= 21; h++) {
      final s = m[d][h] + m[d][h + 1] + m[d][h + 2];
      if (s > best.total) best = (weekday: d + 1, fromHour: h, total: s);
    }
  }
  return best;
}

/// Thứ trong tuần làm nhiều việc nhất (1–7) và tổng mỗi thứ.
List<int> totalsByWeekday(List<List<int>> m) => [for (final r in m) r.fold(0, (a, b) => a + b)];

/// Tỉ lệ việc có hạn được xong đúng hạn (trễ ≤ 5 phút vẫn tính đúng hạn), trong [start, end).
({int onTime, int withDue})? onTimeRate(Iterable<Task> tasks, DateTime start, DateTime end) {
  var on = 0, all = 0;
  for (final t in tasks) {
    if (!_counts(t) || t.dueAt == null) continue;
    final c = t.completedAt!;
    if (c.isBefore(start) || !c.isBefore(end)) continue;
    all++;
    if (!c.isAfter(t.dueAt!.add(const Duration(minutes: 5)))) on++;
  }
  return all == 0 ? null : (onTime: on, withDue: all);
}

/// Việc xong theo nhãn trong [start, end), nhiều nhất trước. Việc không nhãn gộp "Không nhãn".
List<(String, int)> doneByTag(Iterable<Task> tasks, DateTime start, DateTime end, {int top = 5}) {
  final m = <String, int>{};
  for (final t in tasks) {
    if (!_counts(t)) continue;
    final c = t.completedAt!;
    if (c.isBefore(start) || !c.isBefore(end)) continue;
    final k = t.tag.isEmpty ? 'Không nhãn' : t.tag;
    m[k] = (m[k] ?? 0) + 1;
  }
  final out = [for (final e in m.entries) (e.key, e.value)]..sort((a, b) => b.$2.compareTo(a.$2));
  if (out.length <= top) return out;
  final rest = out.skip(top).fold(0, (a, e) => a + e.$2);
  return [...out.take(top), ('Khác', rest)];
}

const weekdayNames = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật'];

/// Câu tóm tắt giờ hiệu quả.
String describeBestSlot(({int weekday, int fromHour, int total})? b) {
  if (b == null) return 'Chưa đủ dữ liệu. Khi bạn xong thêm vài việc, app sẽ cho biết bạn hay làm tốt vào lúc nào.';
  return 'Ba tháng gần đây, bạn xong nhiều việc nhất vào ${weekdayNames[b.weekday - 1].toLowerCase()}, '
      'khoảng ${b.fromHour}–${b.fromHour + 3} giờ. Thử xếp việc khó vào khung này.';
}
