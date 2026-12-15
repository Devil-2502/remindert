/// Định dạng ngày giờ ngắn gọn bằng tiếng Việt, ví dụ "Hôm nay, 20:00".
String formatDue(DateTime? d, {DateTime? now}) {
  if (d == null) return 'Chưa đặt giờ';
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  final hm = formatTime(d);
  if (diff == 0) return 'Hôm nay, $hm';
  if (diff == 1) return 'Ngày mai, $hm';
  if (diff == -1) return 'Hôm qua, $hm';
  if (d.year != n.year) return '${_two(d.day)}/${_two(d.month)}/${d.year}, $hm';
  return '${_two(d.day)}/${_two(d.month)}, $hm';
}

/// "08:05".
String formatTime(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

const _weekdays = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ Nhật'];

/// "Thứ Ba, 8 tháng 12".
String formatLongDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} tháng ${d.month}';

/// Khoảng thời gian đã quá hạn, ví dụ "quá hạn 2 giờ".
String formatOverdue(DateTime due, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(due);
  if (diff.inMinutes < 60) return 'Quá hạn ${diff.inMinutes < 1 ? 1 : diff.inMinutes} phút';
  if (diff.inHours < 24) return 'Quá hạn ${diff.inHours} giờ';
  return 'Quá hạn ${diff.inDays} ngày';
}

String _two(int n) => n.toString().padLeft(2, '0');

/// "08/12/2026, 14:05".
String formatDateTimeFull(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}, ${formatTime(d)}';

/// Mô tả khoảng phút nhắc trước, ví dụ "15 phút", "1 giờ", "1 ngày".
String formatMinutes(int m) {
  if (m <= 0) return '0 phút';
  if (m % 1440 == 0) return '${m ~/ 1440} ngày';
  if (m % 60 == 0) return '${m ~/ 60} giờ';
  return '$m phút';
}

/// Thời lượng đã làm, ví dụ "45 phút", "1 giờ 20 phút" (không đổi sang ngày).
String formatDuration(int m) {
  if (m < 60) return '${m < 0 ? 0 : m} phút';
  final h = m ~/ 60, r = m % 60;
  return r == 0 ? '$h giờ' : '$h giờ $r phút';
}

/// "08/12".
String formatShortDate(DateTime d) => '${_two(d.day)}/${_two(d.month)}';
