import 'models.dart';

/// 5.1: gợi ý giờ nhắc theo thói quen của chính bạn, tính hoàn toàn trên máy.
///
/// Lấy giờ nhắc của các việc bạn tạo trong [days] ngày gần đây, làm tròn
/// 15 phút, giữ những giờ dùng ít nhất [minUses] lần, nhiều nhất trước.
/// Bỏ các giờ đã có sẵn trong chip mặc định ([exclude], phút trong ngày).
/// Trả về phút trong ngày, tối đa [top] giá trị.
List<int> suggestReminderMinutes(
  Iterable<Task> tasks,
  DateTime now, {
  int days = 60,
  int minUses = 3,
  int top = 2,
  Set<int> exclude = const {8 * 60, 20 * 60},
}) {
  final since = now.subtract(Duration(days: days));
  final count = <int, int>{};
  for (final t in tasks) {
    if (t.deletedAt != null || t.createdAt.isBefore(since)) continue;
    final at = t.remindAt ?? t.dueAt;
    if (at == null) continue;
    final m = at.hour * 60 + at.minute;
    if (m == 0 || m == 23 * 60 + 59) continue; // Việc "cả ngày" / cuối ngày, không phải giờ chọn.
    final r = ((m + 7) ~/ 15 * 15) % (24 * 60);
    count[r] = (count[r] ?? 0) + 1;
  }
  final list = count.entries.where((e) => e.value >= minUses && !exclude.contains(e.key)).toList()
    ..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
  return [for (final e in list.take(top)) e.key];
}

/// Lần kế tiếp của giờ [minute] tính từ [now] (hôm nay nếu còn ≥ 10 phút, không thì mai).
DateTime nextAtMinute(DateTime now, int minute) {
  final today = DateTime(now.year, now.month, now.day, minute ~/ 60, minute % 60);
  return today.isAfter(now.add(const Duration(minutes: 10)))
      ? today
      : DateTime(now.year, now.month, now.day + 1, minute ~/ 60, minute % 60);
}
