/// Nhập việc từ nơi khác (5.5).
///
/// * Lịch .ics (Google Calendar, Outlook, Lịch Apple…): sự kiện thành việc có
///   giờ (giữ thời lượng, lặp lại, nhắc trước), VTODO thành việc cần làm.
/// * Google Tasks (tệp Tasks.json trong Google Takeout).
/// * Todoist (CSV xuất từ dự án), CSV của chính ReminderT, CSV chung có cột
///   tên việc / hạn / ghi chú.
/// * Danh sách chữ: mỗi dòng một việc, đọc thời gian như ô Thêm nhanh.
///
/// Mọi hàm ở đây thuần (không đụng cơ sở dữ liệu) để dễ kiểm thử. Màn hình
/// xem trước (screens/import_screen.dart) cho người dùng bỏ chọn trước khi thêm.
library;

import 'dart:convert';

import 'models.dart';
import 'quick_parse.dart';

enum ImportSource { ics, googleTasks, todoist, csv, text }

const importSourceLabels = {
  ImportSource.ics: 'Lịch .ics',
  ImportSource.googleTasks: 'Google Tasks',
  ImportSource.todoist: 'Todoist',
  ImportSource.csv: 'Bảng CSV',
  ImportSource.text: 'Danh sách chữ',
};

/// Một việc đọc được, chờ người dùng xác nhận.
class ImportDraft {
  final String title;
  final String description;

  /// Giờ bắt đầu (việc có giờ) hoặc hạn (việc không có thời lượng).
  final DateTime? start;
  final int durationMin;
  final RepeatRule rule;
  final Priority priority;
  final String tag;

  /// Số phút nhắc trước; null = không nhắc riêng (dùng mặc định 0).
  final int? remindBefore;
  final bool done;

  /// Gợi ý có nên chọn sẵn không (đã xong, đã qua thì không).
  final bool suggested;

  /// Ghi chú cho người dùng ("Hạn trong Todoist: every monday" chưa hiểu…).
  final String? warning;

  const ImportDraft({
    required this.title,
    this.description = '',
    this.start,
    this.durationMin = 0,
    this.rule = RepeatRule.none,
    this.priority = Priority.medium,
    this.tag = '',
    this.remindBefore,
    this.done = false,
    this.suggested = true,
    this.warning,
  });

  DateTime? get dueAt => start?.add(Duration(minutes: durationMin));

  ImportDraft copyWith({String? description}) => ImportDraft(
        title: title,
        description: description ?? this.description,
        start: start,
        durationMin: durationMin,
        rule: rule,
        priority: priority,
        tag: tag,
        remindBefore: remindBefore,
        done: done,
        suggested: suggested,
        warning: warning,
      );

  Task toTask(DateTime now, {int? listId}) {
    final due = dueAt;
    return Task(
      title: title,
      description: description,
      dueAt: due,
      durationMin: due == null ? 0 : durationMin,
      priority: priority,
      rule: due == null ? RepeatRule.none : rule,
      repeatAnchor: due != null && rule.repeats ? due : null,
      tag: tag,
      remindBefore: _snapRemind(remindBefore ?? 0),
      done: done,
      completedAt: done ? now : null,
      createdAt: now,
      listId: listId,
    );
  }
}

int _snapRemind(int m) {
  if (m <= 0) return 0;
  var best = 0;
  for (final k in remindBeforeOptions.keys) {
    if ((k - m).abs() < (best - m).abs()) best = k;
  }
  return best;
}

class ImportResult {
  final ImportSource source;
  final List<ImportDraft> drafts;

  /// Số mục bỏ qua (đã huỷ, đã xoá, không có tên…).
  final int skipped;
  const ImportResult(this.source, this.drafts, {this.skipped = 0});
}

class ImportFormatException implements Exception {
  final String message;
  const ImportFormatException(this.message);
  @override
  String toString() => message;
}

/// Đoán loại tệp theo tên và nội dung rồi đọc.
ImportResult parseImport(String text, {String name = '', required DateTime now}) {
  final body = text.startsWith('﻿') ? text.substring(1) : text;
  final trimmed = body.trimLeft();
  final lower = name.toLowerCase();
  if (trimmed.startsWith('BEGIN:VCALENDAR') || lower.endsWith('.ics')) return parseIcs(body, now: now);
  if (trimmed.startsWith('{') || trimmed.startsWith('[') || lower.endsWith('.json')) {
    return parseGoogleTasks(body, now: now);
  }
  if (lower.endsWith('.csv') || _looksLikeCsv(body)) return parseCsvTasks(body, now: now);
  return parseTextList(body, now: now);
}

bool _looksLikeCsv(String s) {
  final first = s.split('\n').first.toLowerCase();
  return first.contains(',') &&
      (first.contains('content') || first.contains('title') || first.contains('tên việc') || first.contains('type'));
}

// ---------------------------------------------------------------- .ics

/// Múi giờ cố định hay gặp (không đổi giờ mùa hè). Múi khác coi như giờ máy.
const _fixedZones = {
  'asia/ho_chi_minh': 420,
  'asia/saigon': 420,
  'asia/bangkok': 420,
  'asia/jakarta': 420,
  'asia/phnom_penh': 420,
  'asia/vientiane': 420,
  'asia/singapore': 480,
  'asia/kuala_lumpur': 480,
  'asia/shanghai': 480,
  'asia/hong_kong': 480,
  'asia/taipei': 480,
  'asia/manila': 480,
  'asia/tokyo': 540,
  'asia/seoul': 540,
  'asia/kolkata': 330,
  'asia/calcutta': 330,
  'utc': 0,
  'etc/utc': 0,
  'gmt': 0,
};

class _Prop {
  final String name;
  final Map<String, String> params;
  final String value;
  _Prop(this.name, this.params, this.value);
}

List<String> _unfold(String text) {
  final out = <String>[];
  for (final raw in text.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
    if ((raw.startsWith(' ') || raw.startsWith('\t')) && out.isNotEmpty) {
      out[out.length - 1] += raw.substring(1);
    } else if (raw.isNotEmpty) {
      out.add(raw);
    }
  }
  return out;
}

_Prop? _prop(String line) {
  // Tìm dấu ':' đầu tiên không nằm trong ngoặc kép của tham số.
  var quoted = false;
  var colon = -1;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') quoted = !quoted;
    if (c == ':' && !quoted) {
      colon = i;
      break;
    }
  }
  if (colon < 0) return null;
  final head = line.substring(0, colon).split(';');
  final params = <String, String>{};
  for (final p in head.skip(1)) {
    final eq = p.indexOf('=');
    if (eq > 0) params[p.substring(0, eq).toUpperCase()] = p.substring(eq + 1).replaceAll('"', '');
  }
  return _Prop(head.first.toUpperCase(), params, line.substring(colon + 1));
}

String _unescape(String s) =>
    s.replaceAll(r'\n', '\n').replaceAll(r'\N', '\n').replaceAll(r'\,', ',').replaceAll(r'\;', ';').replaceAll(r'\\', r'\');

/// Đọc DTSTART / DTEND / DUE. Trả về (thời điểm theo giờ máy, chỉ có ngày?).
(DateTime, bool)? _icsDate(_Prop p) {
  final v = p.value.trim();
  final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$').firstMatch(v);
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  if (m[4] == null || p.params['VALUE'] == 'DATE') return (DateTime(y, mo, d), true);
  final h = int.parse(m[4]!), mi = int.parse(m[5]!), s = int.parse(m[6] ?? '0');
  if (m[7] != null) return (DateTime.utc(y, mo, d, h, mi, s).toLocal(), false);
  final tz = p.params['TZID']?.toLowerCase();
  final off = tz == null ? null : _fixedZones[tz];
  if (off != null) return (DateTime.utc(y, mo, d, h, mi, s).subtract(Duration(minutes: off)).toLocal(), false);
  return (DateTime(y, mo, d, h, mi, s), false);
}

/// "-PT15M", "-PT1H30M", "-P1D", "PT0S" → số phút trước (≥ 0).
int? _icsDurationMin(String v) {
  final m = RegExp(r'^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$').firstMatch(v.trim());
  if (m == null) return null;
  int n(int i) => int.tryParse(m[i] ?? '') ?? 0;
  return n(2) * 7 * 1440 + n(3) * 1440 + n(4) * 60 + n(5) + (n(6) >= 30 ? 1 : 0);
}

const _icsDays = {'MO': 1, 'TU': 2, 'WE': 3, 'TH': 4, 'FR': 5, 'SA': 6, 'SU': 7};

/// RRULE → [RepeatRule]. null nếu không hiểu (người dùng được báo).
RepeatRule? icsRule(String v, DateTime start) {
  final parts = <String, String>{};
  for (final kv in v.split(';')) {
    final eq = kv.indexOf('=');
    if (eq > 0) parts[kv.substring(0, eq).toUpperCase()] = kv.substring(eq + 1).toUpperCase();
  }
  var interval = int.tryParse(parts['INTERVAL'] ?? '') ?? 1;
  if (interval < 1) interval = 1;
  final count = int.tryParse(parts['COUNT'] ?? '');
  DateTime? until;
  final u = parts['UNTIL'];
  if (u != null) {
    final d = _icsDate(_Prop('UNTIL', const {}, u));
    if (d != null) until = DateTime(d.$1.year, d.$1.month, d.$1.day);
  }
  switch (parts['FREQ']) {
    case 'DAILY':
      return RepeatRule(kind: Repeat.daily, interval: interval, count: count, until: until);
    case 'WEEKLY':
      var mask = 0;
      for (final d in (parts['BYDAY'] ?? '').split(',')) {
        final w = _icsDays[d.replaceAll(RegExp(r'[^A-Z]'), '')];
        if (w != null) mask |= weekdayBit(w);
      }
      return RepeatRule(kind: Repeat.weekly, interval: interval, weekdays: mask, count: count, until: until);
    case 'MONTHLY':
      var w = 0;
      final byDay = parts['BYDAY'];
      final byMonthDay = parts['BYMONTHDAY'];
      if (byDay != null && !byDay.contains(',')) {
        final m = RegExp(r'^([+-]?\d)?([A-Z]{2})$').firstMatch(byDay);
        final day = m == null ? null : _icsDays[m[2]];
        if (m == null || day == null) return null;
        var nth = int.tryParse(m[1] ?? '') ?? ((start.day - 1) ~/ 7 + 1);
        if (nth < 0) nth = 5;
        if (nth == 0 || nth > 5) return null;
        w = nth * 8 + day;
      } else if (byMonthDay == '-1') {
        w = monthlyLastDay;
      } else if (byDay != null) {
        return null;
      }
      return RepeatRule(kind: Repeat.monthly, interval: interval, weekdays: w, count: count, until: until);
    case 'YEARLY':
      return RepeatRule(kind: Repeat.monthly, interval: 12 * interval, count: count, until: until);
  }
  return null;
}

Priority _icsPriority(String? v) {
  final n = int.tryParse(v ?? '') ?? 0;
  if (n >= 1 && n <= 4) return Priority.high;
  if (n >= 6) return Priority.low;
  return Priority.medium;
}

ImportResult parseIcs(String text, {required DateTime now}) {
  final lines = _unfold(text);
  if (!lines.any((l) => l.toUpperCase().startsWith('BEGIN:VCALENDAR'))) {
    throw const ImportFormatException('Tệp này không phải lịch .ics.');
  }
  final drafts = <ImportDraft>[];
  var skipped = 0;
  // Sự kiện lặp có ngoại lệ (RECURRENCE-ID) xuất hiện nhiều lần với cùng UID: giữ bản gốc.
  final seenUid = <String>{};
  List<_Prop>? cur;
  String? kind;
  var depth = 0; // Bên trong VALARM.
  int? alarmMin;
  for (final line in lines) {
    final p = _prop(line);
    if (p == null) continue;
    if (p.name == 'BEGIN') {
      final v = p.value.toUpperCase();
      if (cur == null && (v == 'VEVENT' || v == 'VTODO')) {
        cur = [];
        kind = v;
        alarmMin = null;
      } else if (cur != null) {
        depth++;
      }
      continue;
    }
    if (p.name == 'END') {
      if (cur != null && depth > 0) {
        depth--;
        continue;
      }
      if (cur != null && p.value.toUpperCase() == kind) {
        final d = _icsItem(cur, kind!, alarmMin, now, seenUid);
        d == null ? skipped++ : drafts.add(d);
        cur = null;
        kind = null;
      }
      continue;
    }
    if (cur == null) continue;
    if (depth > 0) {
      if (p.name == 'TRIGGER' && alarmMin == null && p.params['VALUE'] != 'DATE-TIME') {
        final v = p.value.trim();
        final mins = _icsDurationMin(v);
        if (mins != null) alarmMin = v.startsWith('-') || mins == 0 ? mins : 0;
      }
      continue;
    }
    cur.add(p);
  }
  if (drafts.isEmpty && skipped == 0) throw const ImportFormatException('Lịch này không có sự kiện hay việc nào.');
  return ImportResult(ImportSource.ics, drafts, skipped: skipped);
}

ImportDraft? _icsItem(List<_Prop> props, String kind, int? alarmMin, DateTime now, Set<String> seenUid) {
  _Prop? get(String n) {
    for (final p in props) {
      if (p.name == n) return p;
    }
    return null;
  }

  final status = get('STATUS')?.value.toUpperCase();
  if (status == 'CANCELLED') return null;
  if (get('RECURRENCE-ID') != null) return null;
  final uid = get('UID')?.value;
  if (uid != null && !seenUid.add(uid)) return null;
  final title = _unescape(get('SUMMARY')?.value ?? '').trim();
  final desc = _unescape(get('DESCRIPTION')?.value ?? '').trim();
  final cats = get('CATEGORIES')?.value;
  final tag = cats == null ? '' : _unescape(cats.split(RegExp(r'(?<!\\),')).first).trim();
  final priority = _icsPriority(get('PRIORITY')?.value);
  final name = title.isEmpty ? (desc.isEmpty ? '' : desc.split('\n').first) : title;
  if (name.isEmpty) return null;

  if (kind == 'VTODO') {
    final due = get('DUE') == null ? null : _icsDate(get('DUE')!);
    final done = status == 'COMPLETED';
    final start = due == null ? null : (due.$2 ? DateTime(due.$1.year, due.$1.month, due.$1.day, 9) : due.$1);
    return ImportDraft(
      title: name,
      description: title.isEmpty ? '' : desc,
      start: start,
      priority: priority,
      tag: tag,
      remindBefore: alarmMin,
      done: done,
      suggested: !done,
    );
  }

  final ds = get('DTSTART');
  final s = ds == null ? null : _icsDate(ds);
  if (s == null) return null;
  final (startRaw, allDay) = s;
  final start = allDay ? DateTime(startRaw.year, startRaw.month, startRaw.day, 9) : startRaw;
  var dur = 0;
  if (!allDay) {
    final de = get('DTEND');
    final e = de == null ? null : _icsDate(de);
    if (e != null) {
      dur = e.$1.difference(startRaw).inMinutes;
    } else if (get('DURATION') case final d?) {
      dur = _icsDurationMin(d.value) ?? 0;
    }
    if (dur < 0 || dur > 24 * 60) dur = 0;
  }
  String? warning;
  var rule = RepeatRule.none;
  final rr = get('RRULE');
  if (rr != null) {
    final r = icsRule(rr.value, start);
    if (r == null) {
      warning = 'Kiểu lặp này chưa hỗ trợ, chỉ thêm lần đầu.';
    } else {
      rule = r;
    }
  }
  final end = start.add(Duration(minutes: dur));
  final past = !rule.repeats && end.isBefore(now);
  final ruleEnded = rule.repeats && rule.until != null && rule.until!.isBefore(DateTime(now.year, now.month, now.day));
  return ImportDraft(
    title: name,
    description: title.isEmpty ? '' : desc,
    start: start,
    durationMin: dur,
    rule: ruleEnded ? RepeatRule.none : rule,
    priority: priority,
    tag: tag,
    remindBefore: alarmMin,
    suggested: !past && !ruleEnded,
    warning: warning ?? (allDay ? 'Sự kiện cả ngày, đặt lúc 9:00.' : null),
  );
}

// ---------------------------------------------------------------- Google Tasks

ImportResult parseGoogleTasks(String text, {required DateTime now}) {
  Object? j;
  try {
    j = jsonDecode(text);
  } catch (_) {
    throw const ImportFormatException('Tệp JSON không đọc được.');
  }
  // Takeout: {"kind":"tasks#taskLists","items":[{"title":…,"items":[…]}]}
  // API: {"items":[task…]} hoặc một danh sách task.
  final lists = <(String, List)>[];
  if (j is Map && j['items'] is List) {
    final items = j['items'] as List;
    if (items.isNotEmpty && items.first is Map && (items.first as Map)['items'] is List ||
        j['kind'] == 'tasks#taskLists') {
      for (final l in items.whereType<Map>()) {
        lists.add(('${l['title'] ?? ''}', (l['items'] as List?) ?? const []));
      }
    } else {
      lists.add(('', items));
    }
  } else if (j is List) {
    lists.add(('', j));
  } else {
    throw const ImportFormatException('Không nhận ra tệp Google Tasks. Hãy chọn tệp Tasks.json trong Google Takeout.');
  }
  final drafts = <ImportDraft>[];
  var skipped = 0;
  for (final (listTitle, items) in lists) {
    final titles = {
      for (final t in items.whereType<Map>())
        if (t['id'] != null) '${t['id']}': '${t['title'] ?? ''}'
    };
    for (final t in items.whereType<Map>()) {
      final title = '${t['title'] ?? ''}'.trim();
      if (title.isEmpty || t['deleted'] == true || t['hidden'] == true && t['status'] != 'completed') {
        skipped++;
        continue;
      }
      final done = t['status'] == 'completed';
      DateTime? start;
      final due = DateTime.tryParse('${t['due'] ?? ''}');
      // Google Tasks chỉ giữ ngày (giờ luôn là 00:00 UTC).
      if (due != null) start = DateTime(due.year, due.month, due.day, 9);
      final parent = t['parent'] == null ? null : titles['${t['parent']}'];
      final notes = '${t['notes'] ?? ''}'.trim();
      drafts.add(ImportDraft(
        title: title,
        description: [if (parent != null && parent.isNotEmpty) 'Việc con của: $parent', if (notes.isNotEmpty) notes].join('\n'),
        start: start,
        tag: listTitle == 'My Tasks' || listTitle == 'Việc cần làm của tôi' ? '' : listTitle,
        done: done,
        suggested: !done,
      ));
    }
  }
  if (drafts.isEmpty && skipped == 0) throw const ImportFormatException('Tệp không có việc nào.');
  return ImportResult(ImportSource.googleTasks, drafts, skipped: skipped);
}

// ---------------------------------------------------------------- CSV

/// Đọc CSV theo RFC 4180 (ngoặc kép, xuống dòng trong ô). Tự nhận dấu ; nếu
/// dòng đầu dùng dấu ; (Excel tiếng Việt).
List<List<String>> readCsv(String text) {
  final s = text.startsWith('﻿') ? text.substring(1) : text;
  final firstLine = s.split('\n').first;
  final sep = firstLine.split(';').length > firstLine.split(',').length ? ';' : ',';
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < s.length && s[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == sep) {
      row.add(cell.toString());
      cell.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      if (row.any((x) => x.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      cell.write(c);
    }
  }
  row.add(cell.toString());
  if (row.any((x) => x.trim().isNotEmpty)) rows.add(row);
  return rows;
}

/// "2026-12-20 14:30", "2026-12-20", "20/12/2026 14:30", "20/12/2026".
DateTime? parseLooseDate(String v) {
  final s = v.trim();
  if (s.isEmpty) return null;
  var m = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ T](\d{1,2}):(\d{2}))?').firstMatch(s);
  if (m != null) {
    return DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), int.tryParse(m[4] ?? '') ?? 9,
        int.tryParse(m[5] ?? '') ?? 0);
  }
  m = RegExp(r'^(\d{1,2})[/.](\d{1,2})[/.](\d{4})(?:\s+(\d{1,2}):(\d{2}))?').firstMatch(s);
  if (m != null) {
    return DateTime(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!), int.tryParse(m[4] ?? '') ?? 9,
        int.tryParse(m[5] ?? '') ?? 0);
  }
  return null;
}

ImportResult parseCsvTasks(String text, {required DateTime now}) {
  final rows = readCsv(text);
  if (rows.length < 2) throw const ImportFormatException('Bảng không có dòng nào ngoài tiêu đề.');
  final head = [for (final h in rows.first) h.trim().toLowerCase()];
  int col(List<String> names) => head.indexWhere(names.contains);
  final isTodoist = head.contains('type') && head.contains('content');
  final source = isTodoist ? ImportSource.todoist : ImportSource.csv;
  final iTitle = col(['content', 'title', 'name', 'task', 'tên việc', 'tên', 'việc', 'tiêu đề']);
  if (iTitle < 0) {
    throw const ImportFormatException('Không thấy cột tên việc. Dòng đầu cần có cột "Tên việc" hoặc "Title".');
  }
  final iDesc = col(['description', 'notes', 'note', 'mô tả', 'ghi chú']);
  final iDue = col(['date', 'due', 'due date', 'hạn', 'ngày']);
  final iStart = col(['bắt đầu', 'start']);
  final iDur = col(['thời lượng (phút)', 'duration']);
  final iDurUnit = col(['duration_unit']);
  final iPri = col(['priority', 'ưu tiên']);
  final iTag = col(['nhãn', 'tag', 'labels']);
  final iStatus = col(['trạng thái', 'status']);
  final iType = col(['type']);
  final iIndent = col(['indent']);
  String at(List<String> r, int i) => i >= 0 && i < r.length ? r[i].trim() : '';

  final drafts = <ImportDraft>[];
  var skipped = 0;
  var section = '';
  String? parentTitle;
  for (final r in rows.skip(1)) {
    final type = at(r, iType).toLowerCase();
    if (isTodoist && type == 'section') {
      section = at(r, iTitle);
      continue;
    }
    if (isTodoist && type == 'note' && drafts.isNotEmpty) {
      final last = drafts.removeLast();
      final note = at(r, iTitle);
      drafts.add(last.copyWith(description: [last.description, note].where((x) => x.isNotEmpty).join('\n')));
      continue;
    }
    if (isTodoist && type.isNotEmpty && type != 'task') {
      skipped++;
      continue;
    }
    final status = at(r, iStatus).toLowerCase();
    if (status == 'thùng rác') {
      skipped++;
      continue;
    }
    var title = at(r, iTitle);
    if (title.isEmpty) {
      skipped++;
      continue;
    }
    // Todoist: nhãn dạng @nhan trong tên, ưu tiên 1 (cao nhất) → 4.
    var tag = at(r, iTag);
    if (isTodoist) {
      final labels = RegExp(r'(^|\s)@(\S+)').allMatches(title).map((m) => m[2]!).toList();
      if (labels.isNotEmpty) {
        tag = labels.first;
        title = title.replaceAll(RegExp(r'(^|\s)@\S+'), '').trim();
      }
      if (tag.isEmpty) tag = section;
    }
    final indent = int.tryParse(at(r, iIndent)) ?? 1;
    if (indent <= 1) parentTitle = title;
    final pri = at(r, iPri).toLowerCase();
    // Todoist: 1 = p1 (cao nhất), 4 = p4 (mặc định, không ưu tiên).
    final priority = isTodoist
        ? switch (pri) { '1' => Priority.high, '3' => Priority.low, _ => Priority.medium }
        : (pri.startsWith('cao') || pri == 'high' || pri == '1'
            ? Priority.high
            : pri.startsWith('thấp') || pri == 'low' || pri == '3'
                ? Priority.low
                : Priority.medium);
    final dueText = at(r, iDue);
    final startText = at(r, iStart);
    var dur = int.tryParse(at(r, iDur)) ?? 0;
    if (at(r, iDurUnit).toLowerCase() == 'day') dur = 0;
    DateTime? start;
    String? warning;
    var rule = RepeatRule.none;
    if (startText.isNotEmpty) {
      start = parseLooseDate(startText);
    } else if (dueText.isNotEmpty) {
      final d = parseLooseDate(dueText);
      if (d != null) {
        start = dur > 0 ? d.subtract(Duration(minutes: dur)) : d;
      } else {
        // Todoist ghi hạn bằng chữ (thường tiếng Anh): đọc kiểu Anh trước, rồi kiểu Việt.
        final en = parseEnglishDate(dueText, now);
        if (en != null) {
          (start, rule) = en;
        } else {
          final q = parseQuickAdd(dueText, now);
          start = q.due;
          rule = q.due == null ? RepeatRule.none : q.rule;
        }
        if (start == null) warning = 'Chưa hiểu hạn "$dueText", thêm không có hạn.';
      }
    }
    final done = status == 'xong' || status == 'bỏ qua' || status == 'completed' || status == 'done';
    final desc = [
      if (isTodoist && indent > 1 && parentTitle != null && parentTitle != title) 'Việc con của: $parentTitle',
      at(r, iDesc),
    ].where((x) => x.isNotEmpty).join('\n');
    drafts.add(ImportDraft(
      title: title,
      description: desc,
      start: start,
      durationMin: start == null ? 0 : dur,
      rule: rule,
      priority: priority,
      tag: tag,
      done: done,
      suggested: !done,
      warning: warning,
    ));
  }
  if (drafts.isEmpty) throw const ImportFormatException('Không đọc được việc nào trong bảng.');
  return ImportResult(source, drafts, skipped: skipped);
}

// ---------------------------------------------------------------- Danh sách chữ

ImportResult parseTextList(String text, {required DateTime now}) {
  final drafts = <ImportDraft>[];
  var skipped = 0;
  for (final raw in text.split(RegExp(r'\r?\n'))) {
    var line = raw.trim();
    if (line.isEmpty) continue;
    final done = RegExp(r'^[-*•]?\s*\[[xX✓]\]').hasMatch(line) || line.startsWith('✅') || line.startsWith('☑');
    line = line.replaceFirst(RegExp(r'^([-*•+]|\d{1,3}[.)]|\[[ xX✓]?\]|☐|☑|✅|□)\s*'), '');
    line = line.replaceFirst(RegExp(r'^\[[ xX✓]?\]\s*'), '').trim();
    if (line.isEmpty) {
      skipped++;
      continue;
    }
    final q = parseQuickAdd(line, now);
    final title = q.title.trim().isEmpty ? line : q.title.trim();
    final due = q.due ?? (q.candidates.isNotEmpty ? q.candidates.first : null);
    drafts.add(ImportDraft(
      title: title,
      start: due,
      durationMin: due == null ? 0 : q.durationMin,
      rule: due == null ? RepeatRule.none : q.rule,
      priority: q.high ? Priority.high : Priority.medium,
      done: done,
      suggested: !done,
      warning: q.due == null && q.candidates.isNotEmpty ? 'Giờ chưa rõ sáng hay chiều, đã chọn ${_hm(due!)}.' : null,
    ));
  }
  if (drafts.isEmpty) throw const ImportFormatException('Không có dòng nào để thêm.');
  return ImportResult(ImportSource.text, drafts, skipped: skipped);
}

String _hm(DateTime d) => '${d.hour}:${d.minute.toString().padLeft(2, '0')}';


// ---------------------------------------------------------------- Ngày tiếng Anh (Todoist)

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6, //
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
};
const _weekdaysEn = {
  'mon': 1, 'tue': 2, 'wed': 3, 'thu': 4, 'fri': 5, 'sat': 6, 'sun': 7, //
};

/// Đọc ngày kiểu Todoist tiếng Anh: "today", "tomorrow 9am", "Dec 20",
/// "20 Dec 2026 14:00", "every day", "every monday at 7pm", "every weekday",
/// "every 2 weeks". null nếu không hiểu.
(DateTime?, RepeatRule)? parseEnglishDate(String input, DateTime now) {
  var s = input.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return null;
  // Giờ.
  int? hour, minute;
  final tm = RegExp(r'(?:\bat )?\b(\d{1,2})(?::(\d{2}))? ?(am|pm)\b|(?:\bat )?\b(\d{1,2}):(\d{2})\b').firstMatch(s);
  if (tm != null) {
    if (tm[3] != null) {
      var h = int.parse(tm[1]!);
      if (h > 12) return null;
      if (tm[3] == 'pm' && h < 12) h += 12;
      if (tm[3] == 'am' && h == 12) h = 0;
      hour = h;
      minute = int.tryParse(tm[2] ?? '') ?? 0;
    } else {
      hour = int.parse(tm[4]!);
      minute = int.parse(tm[5]!);
      if (hour > 23 || minute > 59) return null;
    }
    s = (s.substring(0, tm.start) + s.substring(tm.end)).trim();
  }
  DateTime at(DateTime d) => DateTime(d.year, d.month, d.day, hour ?? 9, minute ?? 0);
  final today = DateTime(now.year, now.month, now.day);

  // Lặp lại.
  final ev = RegExp(r'^(?:every|ev)(?: (\d+))? ?(weekday|workday|days|day|weeks|week|months|month|years|year|[a-z]+)?(.*)$').firstMatch(s);
  if (ev != null || s == 'daily' || s == 'weekly' || s == 'monthly' || s == 'yearly') {
    final n = int.tryParse(ev?[1] ?? '') ?? 1;
    final unit = ev?[2] ?? s;
    RepeatRule rule;
    DateTime first;
    if (unit.startsWith('day') || unit == 'daily') {
      rule = RepeatRule(kind: Repeat.daily, interval: n);
      first = at(today);
      if (first.isBefore(now)) first = first.add(const Duration(days: 1));
    } else if (unit == 'weekday' || unit == 'workday') {
      rule = RepeatRule(kind: Repeat.weekly, weekdays: [1, 2, 3, 4, 5].fold(0, (m, d) => m | weekdayBit(d)));
      first = at(today);
      while (first.weekday > 5 || first.isBefore(now)) {
        first = first.add(const Duration(days: 1));
      }
    } else if (unit.startsWith('week') || unit == 'weekly') {
      rule = RepeatRule(kind: Repeat.weekly, interval: n);
      first = at(today);
      if (first.isBefore(now)) first = first.add(const Duration(days: 7));
    } else if (unit.startsWith('month') || unit == 'monthly') {
      rule = RepeatRule(kind: Repeat.monthly, interval: n);
      first = at(today);
      if (first.isBefore(now)) first = DateTime(first.year, first.month + 1, first.day, first.hour, first.minute);
    } else if (unit.startsWith('year') || unit == 'yearly') {
      rule = RepeatRule(kind: Repeat.monthly, interval: 12 * n);
      first = at(today);
    } else {
      // "every monday, friday".
      final names = '$unit${ev?[3] ?? ''}'.split(RegExp(r'[ ,]+|and')).where((x) => x.isNotEmpty);
      var mask = 0;
      for (final nm in names) {
        final w = nm.length >= 3 ? _weekdaysEn[nm.substring(0, 3)] : null;
        if (w == null) return null;
        mask |= weekdayBit(w);
      }
      if (mask == 0) return null;
      rule = RepeatRule(kind: Repeat.weekly, interval: n, weekdays: mask);
      first = at(today);
      while (mask & weekdayBit(first.weekday) == 0 || first.isBefore(now)) {
        first = first.add(const Duration(days: 1));
      }
    }
    return (first, rule);
  }

  if (s == 'today' || s == 'tod' || (s.isEmpty && hour != null)) return (at(today), RepeatRule.none);
  if (s == 'tomorrow' || s == 'tom') return (at(today.add(const Duration(days: 1))), RepeatRule.none);
  final next = RegExp(r'^(?:next )?([a-z]{3})[a-z]*$').firstMatch(s);
  if (next != null && _weekdaysEn[next[1]] != null) {
    var d = today.add(const Duration(days: 1));
    while (d.weekday != _weekdaysEn[next[1]]) {
      d = d.add(const Duration(days: 1));
    }
    return (at(d), RepeatRule.none);
  }
  // "dec 20", "december 20 2026", "20 dec", "20 december 2026".
  var m = RegExp(r'^([a-z]{3})[a-z]*\.? (\d{1,2})(?:st|nd|rd|th)?,?(?: (\d{4}))?$').firstMatch(s);
  int? mo, day, year;
  if (m != null) {
    mo = _months[m[1]];
    day = int.parse(m[2]!);
    year = int.tryParse(m[3] ?? '');
  } else {
    m = RegExp(r'^(\d{1,2})(?:st|nd|rd|th)? ([a-z]{3})[a-z]*\.?,?(?: (\d{4}))?$').firstMatch(s);
    if (m != null) {
      day = int.parse(m[1]!);
      mo = _months[m[2]];
      year = int.tryParse(m[3] ?? '');
    }
  }
  if (mo != null && day != null && day >= 1 && day <= 31) {
    var d = DateTime(year ?? now.year, mo, day);
    if (year == null && d.isBefore(today)) d = DateTime(now.year + 1, mo, day);
    return (at(d), RepeatRule.none);
  }
  return null;
}
