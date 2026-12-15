import 'models.dart';

/// Một đề xuất xếp lịch: đặt [task] bắt đầu lúc [start], dài [minutes] phút.
class SlotSuggestion {
  final Task task;
  final DateTime start;
  final int minutes;
  const SlotSuggestion(this.task, this.start, this.minutes);
  DateTime get end => start.add(Duration(minutes: minutes));
}

/// Kết quả gợi ý: những việc xếp được và những việc không còn chỗ.
class ScheduleSuggestion {
  final List<SlotSuggestion> placed;
  final List<Task> noRoom;
  const ScheduleSuggestion(this.placed, this.noRoom);
  bool get isEmpty => placed.isEmpty;
}

/// Gợi ý xếp các việc chưa có lịch vào chỗ trống của [day], chạy hoàn toàn
/// trên máy, không đoán mò:
///
/// * Chỉ dùng khung giờ [dayStartHour]–[dayEndHour]; hôm nay thì bắt đầu từ
///   giờ hiện tại làm tròn lên 15 phút. Ngày đã qua không gợi ý.
/// * Tránh mọi khung giờ đã có (chưa xong), chừa [buffer] phút giữa hai việc.
/// * Việc ưu tiên cao trước, rồi việc ngắn trước (dễ xếp, nhanh xong), rồi
///   việc tạo sớm hơn. Thời lượng = thời lượng đã đặt, nếu chưa có thì 30 phút.
/// * Không đổi gì cho tới khi người dùng đồng ý; áp dụng có Hoàn tác.
ScheduleSuggestion suggestSchedule({
  required DateTime day,
  required DateTime now,
  required Iterable<Task> busy,
  required Iterable<Task> candidates,
  int dayStartHour = 8,
  int dayEndHour = 22,
  int buffer = 10,
  int defaultMinutes = 30,
}) {
  final d0 = DateTime(day.year, day.month, day.day);
  final today = DateTime(now.year, now.month, now.day);
  if (d0.isBefore(today)) return const ScheduleSuggestion([], []);
  var from = DateTime(d0.year, d0.month, d0.day, dayStartHour);
  final until = DateTime(d0.year, d0.month, d0.day, dayEndHour);
  if (d0 == today && now.isAfter(from)) {
    final m = ((now.minute + 14) ~/ 15) * 15; // Làm tròn lên 15 phút.
    from = DateTime(now.year, now.month, now.day, now.hour).add(Duration(minutes: m));
  }

  // Khoảng bận trong ngày (đã nới thêm [buffer] mỗi bên), sắp theo giờ.
  final taken = <(DateTime, DateTime)>[
    for (final t in busy)
      if (t.isBlock && !t.done && t.deletedAt == null && t.dueAt!.isAfter(from) && t.startAt!.isBefore(until))
        (t.startAt!.subtract(Duration(minutes: buffer)), t.dueAt!.add(Duration(minutes: buffer))),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  final order = [
    for (final t in candidates)
      if (!t.done && t.dueAt == null && t.deletedAt == null && t.id != null) t,
  ]..sort((a, b) {
      final p = b.priority.index.compareTo(a.priority.index);
      if (p != 0) return p;
      final la = a.durationMin > 0 ? a.durationMin : defaultMinutes;
      final lb = b.durationMin > 0 ? b.durationMin : defaultMinutes;
      if (la != lb) return la.compareTo(lb);
      return a.createdAt.compareTo(b.createdAt);
    });

  final placed = <SlotSuggestion>[];
  final noRoom = <Task>[];
  for (final t in order) {
    final len = t.durationMin > 0 ? t.durationMin : defaultMinutes;
    DateTime? found;
    var cursor = from;
    for (final (s, e) in [...taken, (until, until)]) {
      if (!cursor.add(Duration(minutes: len)).isAfter(s) && !cursor.add(Duration(minutes: len)).isAfter(until)) {
        found = cursor;
        break;
      }
      if (e.isAfter(cursor)) cursor = _ceil5(e);
    }
    if (found == null) {
      noRoom.add(t);
      continue;
    }
    final s = found;
    final e = s.add(Duration(minutes: len));
    placed.add(SlotSuggestion(t, s, len));
    taken
      ..add((s, e.add(Duration(minutes: buffer))))
      ..sort((a, b) => a.$1.compareTo(b.$1));
  }
  placed.sort((a, b) => a.start.compareTo(b.start));
  return ScheduleSuggestion(placed, noRoom);
}

DateTime _ceil5(DateTime d) {
  final r = DateTime(d.year, d.month, d.day, d.hour, d.minute - d.minute % 5);
  return r == d ? d : r.add(const Duration(minutes: 5));
}
