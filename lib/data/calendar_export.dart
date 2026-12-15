import 'dart:convert';

import 'models.dart';

/// 5.4: đưa việc sang lịch trên máy. Phần tính toán (không gọi Android) để
/// kiểm thử được: so danh sách việc với các sự kiện đã tạo lần trước, ra
/// những sự kiện cần tạo / sửa / xoá.
///
/// Chỉ đưa việc chưa xong, có hạn, trong khoảng [exportPastDays] ngày trước
/// đến [exportAheadDays] ngày tới. Việc xong / xoá / hết khoảng thì xoá sự kiện.
const exportPastDays = 1;
const exportAheadDays = 60;

/// Sự kiện đã tạo cho một việc: mã sự kiện và dấu nội dung (để biết cần sửa không).
class CalendarLink {
  const CalendarLink(this.eventId, this.hash);
  final int eventId;
  final String hash;
}

Map<int, CalendarLink> parseLinks(String? raw) {
  if (raw == null || raw.isEmpty) return {};
  try {
    final m = jsonDecode(raw) as Map;
    final out = <int, CalendarLink>{};
    for (final e in m.entries) {
      final k = int.tryParse('${e.key}');
      final v = '${e.value}'.split('|');
      final id = v.isEmpty ? null : int.tryParse(v.first);
      if (k != null && id != null) out[k] = CalendarLink(id, v.length > 1 ? v.sublist(1).join('|') : '');
    }
    return out;
  } catch (_) {
    return {};
  }
}

String encodeLinks(Map<int, CalendarLink> links) =>
    jsonEncode({for (final e in links.entries) '${e.key}': '${e.value.eventId}|${e.value.hash}'});

class CalendarPlan {
  const CalendarPlan(this.upserts, this.deletes, this.keep);

  /// Dữ liệu gửi sang Android (key = mã việc).
  final List<Map<String, Object?>> upserts;

  /// Mã sự kiện cần xoá.
  final List<int> deletes;

  /// Liên kết giữ nguyên (không đổi gì).
  final Map<int, CalendarLink> keep;

  bool get isEmpty => upserts.isEmpty && deletes.isEmpty;
}

/// Giờ bắt đầu / kết thúc của sự kiện: khung giờ giữ nguyên; hạn chót là một
/// sự kiện 15 phút kết thúc đúng lúc hạn.
(DateTime, DateTime) eventSpan(Task t) {
  final end = t.dueAt!;
  final start = t.startAt != null && t.startAt!.isBefore(end) ? t.startAt! : end.subtract(const Duration(minutes: 15));
  return (start, end);
}

String eventHash(Task t) {
  final (s, e) = eventSpan(t);
  return '${t.title}|${s.millisecondsSinceEpoch}|${e.millisecondsSinceEpoch}|${t.description.hashCode}';
}

bool exportable(Task t, DateTime now) {
  final d = t.dueAt;
  if (t.id == null || t.done || t.deletedAt != null || d == null) return false;
  final from = DateTime(now.year, now.month, now.day - exportPastDays);
  final to = DateTime(now.year, now.month, now.day + exportAheadDays);
  return !d.isBefore(from) && d.isBefore(to);
}

CalendarPlan planCalendarExport(Iterable<Task> tasks, Map<int, CalendarLink> links, DateTime now) {
  final ups = <Map<String, Object?>>[];
  final keep = <int, CalendarLink>{};
  final wanted = <int>{};
  for (final t in tasks) {
    if (!exportable(t, now)) continue;
    final id = t.id!;
    wanted.add(id);
    final h = eventHash(t);
    final old = links[id];
    if (old != null && old.hash == h) {
      keep[id] = old;
      continue;
    }
    final (s, e) = eventSpan(t);
    ups.add({
      'key': '$id',
      'eventId': old?.eventId,
      'title': t.title,
      'description': [if (t.description.isNotEmpty) t.description, 'Từ ReminderT'].join('\n\n'),
      'begin': s.millisecondsSinceEpoch,
      'end': e.millisecondsSinceEpoch,
      'hash': h,
    });
  }
  final dels = [for (final e in links.entries) if (!wanted.contains(e.key)) e.value.eventId];
  return CalendarPlan(ups, dels, keep);
}
