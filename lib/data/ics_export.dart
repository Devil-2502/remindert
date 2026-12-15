import 'dart:convert';

import 'calendar_export.dart' show eventSpan;
import 'models.dart';

/// 5.4: xuất việc ra tệp lịch .ics (RFC 5545) để nhập vào Google Calendar,
/// Outlook, Lịch của Apple… Việc có giờ thành sự kiện (giữ lịch lặp và lời
/// nhắc), việc không giờ thành mục "việc cần làm" (VTODO).
String buildIcs(Iterable<Task> tasks, {required DateTime now, Map<int, List<Subtask>> subtasks = const {}}) {
  final out = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//ReminderT//Nhac viec//VI',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
    'X-WR-CALNAME:ReminderT',
  ];
  final stamp = icsTime(now);
  for (final t in tasks) {
    if (t.deletedAt != null) continue;
    final subs = subtasks[t.id] ?? const <Subtask>[];
    final desc = [
      if (t.description.isNotEmpty) t.description,
      if (subs.isNotEmpty) subs.map((s) => '${s.done ? '[x]' : '[ ]'} ${s.title}').join('\n'),
    ].join('\n\n');
    final uid = 'remindert-${t.id ?? t.title.hashCode}@remindert.local';
    if (t.dueAt != null) {
      final (start, end) = eventSpan(t);
      out.addAll([
        'BEGIN:VEVENT',
        'UID:$uid',
        'DTSTAMP:$stamp',
        'DTSTART:${icsTime(start)}',
        'DTEND:${icsTime(end)}',
        'SUMMARY:${icsText(t.title)}',
        if (desc.isNotEmpty) 'DESCRIPTION:${icsText(desc)}',
        if (t.tag.isNotEmpty) 'CATEGORIES:${icsText(t.tag)}',
        'PRIORITY:${_priority(t)}',
        if (t.done) 'STATUS:CANCELLED',
        if (!t.done && t.rule.repeats) ?icsRrule(t),
        if (!t.done) ...[
          'BEGIN:VALARM',
          'ACTION:DISPLAY',
          'DESCRIPTION:${icsText(t.title)}',
          // Nhắc trước giờ bắt đầu (hoặc đúng giờ).
          'TRIGGER:-PT${t.remindBefore < 0 ? 0 : t.remindBefore}M',
          'END:VALARM',
        ],
        'END:VEVENT',
      ]);
    } else {
      out.addAll([
        'BEGIN:VTODO',
        'UID:$uid',
        'DTSTAMP:$stamp',
        'SUMMARY:${icsText(t.title)}',
        if (desc.isNotEmpty) 'DESCRIPTION:${icsText(desc)}',
        if (t.tag.isNotEmpty) 'CATEGORIES:${icsText(t.tag)}',
        'PRIORITY:${_priority(t)}',
        'STATUS:${t.done ? 'COMPLETED' : 'NEEDS-ACTION'}',
        if (t.done && t.completedAt != null) 'COMPLETED:${icsTime(t.completedAt!)}',
        'END:VTODO',
      ]);
    }
  }
  out.add('END:VCALENDAR');
  return '${out.map(foldIcsLine).join('\r\n')}\r\n';
}

int _priority(Task t) => switch (t.priority) {
      Priority.high => 1,
      Priority.medium => 5,
      Priority.low => 9,
    };

/// Thời điểm UTC dạng 20261210T013000Z.
String icsTime(DateTime d) {
  final u = d.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}

/// Thoát ký tự đặc biệt trong giá trị chữ.
String icsText(String s) => s
    .replaceAll('\\', '\\\\')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,')
    .replaceAll('\r\n', '\n')
    .replaceAll('\n', '\\n');

/// Gập dòng dài quá 75 byte (không cắt giữa một ký tự UTF-8).
String foldIcsLine(String line) {
  final bytes = utf8.encode(line);
  if (bytes.length <= 75) return line;
  final parts = <String>[];
  var cur = StringBuffer();
  var len = 0;
  var limit = 75;
  for (final rune in line.runes) {
    final ch = String.fromCharCode(rune);
    final n = utf8.encode(ch).length;
    if (len + n > limit) {
      parts.add(cur.toString());
      cur = StringBuffer();
      len = 0;
      limit = 74; // Dòng tiếp theo bắt đầu bằng một dấu cách.
    }
    cur.write(ch);
    len += n;
  }
  parts.add(cur.toString());
  return parts.join('\r\n ');
}

const _byDay = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

/// Dòng RRULE cho việc lặp (null nếu không lặp / đã hết lượt).
String? icsRrule(Task t) {
  final r = t.rule;
  if (!r.repeats) return null;
  final anchor = t.anchor ?? t.dueAt!;
  final parts = <String>[];
  switch (r.kind) {
    case Repeat.daily:
      parts.add('FREQ=DAILY');
    case Repeat.weekly:
      parts.add('FREQ=WEEKLY');
      final mask = r.maskFor(anchor);
      parts.add('BYDAY=${[for (var d = 1; d <= 7; d++) if (mask & weekdayBit(d) != 0) _byDay[d - 1]].join(',')}');
    case Repeat.monthly:
      parts.add('FREQ=MONTHLY');
      final w = r.weekdays;
      if (w == monthlyLastDay) {
        parts.add('BYMONTHDAY=-1');
      } else if (w > 0) {
        final nth = w ~/ 8;
        parts.add('BYDAY=${nth >= 5 ? -1 : nth}${_byDay[w % 8 - 1]}');
      } else if (anchor.day >= 29) {
        // Tháng ngắn hơn dùng ngày cuối tháng (giống trong app).
        parts.add('BYMONTHDAY=${[for (var d = 28; d <= anchor.day; d++) d].join(',')};BYSETPOS=-1');
      } else {
        parts.add('BYMONTHDAY=${anchor.day}');
      }
    case Repeat.none:
      return null;
  }
  if (r.interval > 1) parts.add('INTERVAL=${r.interval}');
  if (r.count != null) {
    final left = r.count! - t.occurrenceIndex;
    if (left <= 0) return null;
    parts.add('COUNT=$left');
  } else if (r.until != null) {
    final u = r.until!;
    parts.add('UNTIL=${icsTime(DateTime(u.year, u.month, u.day, 23, 59, 59))}');
  }
  return 'RRULE:${parts.join(';')}';
}
