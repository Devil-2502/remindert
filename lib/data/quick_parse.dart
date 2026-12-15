import 'recurrence.dart';
import 'vi_text.dart';

/// Kết quả đọc câu thêm nhanh như "Họp nhóm mai 9h".
class QuickParse {
  final String title;

  /// Thời điểm đã hiểu chắc chắn (null nếu không có hoặc còn mơ hồ).
  final DateTime? due;

  /// Các cách hiểu khi câu mơ hồ ("3h" là 3 giờ sáng hay 3 giờ chiều?).
  /// Không tự đoán: người dùng chọn một.
  final List<DateTime> candidates;

  /// Phần chữ đã được hiểu là thời gian (để hiện cho người dùng xác nhận).
  final String matched;

  /// 5.2.1: lặp lại đọc từ câu ("mỗi ngày", "hằng tuần", "thứ 2, 4, 6"…).
  final RepeatRule rule;

  /// 5.2.1: "!!", "!" hoặc "gấp" = ưu tiên cao.
  final bool high;

  /// 5.2.1: thời lượng ("trong 2 tiếng", "trong 30 phút"); 0 = không nói.
  final int durationMin;

  /// 5.2.1: giờ đã hiểu nằm trong quá khứ (vd. "chiều nay" khi đã tối).
  final bool past;

  const QuickParse({
    required this.title,
    this.due,
    this.candidates = const [],
    this.matched = '',
    this.rule = RepeatRule.none,
    this.high = false,
    this.durationMin = 0,
    this.past = false,
  });

  bool get ambiguous => candidates.length > 1;
  bool get hasTime => due != null || candidates.isNotEmpty;

  /// Có hiểu được gì từ câu không (giờ, lặp, ưu tiên hay thời lượng).
  bool get understood => hasTime || rule.repeats || high || durationMin > 0;

  QuickParse _with({String? title, String? matched, RepeatRule? rule, bool? high, int? durationMin}) => QuickParse(
        title: title ?? this.title,
        due: due,
        candidates: candidates,
        matched: matched ?? this.matched,
        rule: rule ?? this.rule,
        high: high ?? this.high,
        durationMin: durationMin ?? this.durationMin,
        past: past,
      );
}

class _Span {
  final int start, end;
  _Span(this.start, this.end);
}

const _weekdayWords = {
  'hai': 1, '2': 1, 'ba': 2, '3': 2, 'tu': 3, '4': 3, 'nam': 4, '5': 4, 'sau': 5, '6': 5, 'bay': 6, '7': 6,
};

/// Thông tin đọc thêm (5.2.1) dùng chung giữa phần đọc lặp lại và phần đọc ngày giờ.
class _Extra {
  /// Các thứ trong tuần khi câu nêu nhiều thứ ("thứ 3, 5"); 0 = không có.
  int weekdayMask = 0;
  bool repeatWord = false;
}

/// Đọc câu thêm nhanh tiếng Việt: ngày giờ, lặp lại, ưu tiên, thời lượng.
/// Tính theo [now] (giờ máy). Viết có dấu hay không dấu đều được.
///
/// Ngày giờ: hôm nay / nay, mai / ngày mai, ngày kia / mốt, thứ 2…thứ 7 /
/// thứ hai…thứ bảy / chủ nhật / CN / T2…T7, 25/12 hoặc 25/12/2027, ngày 15,
/// tuần sau, cuối tuần, cuối tháng, đầu tháng sau, 9h, 9h30, 9:30, 9 giờ 30,
/// sáng / trưa / chiều / tối / đêm, "10 phút nữa", "sau 2 tiếng", "nửa tiếng nữa".
/// Lặp lại: mỗi ngày / hằng ngày, hằng tuần, hằng tháng, mỗi 2 ngày, mỗi sáng,
/// mỗi thứ 2, "thứ 2, 4, 6", ngày thường / trừ cuối tuần.
/// Ưu tiên cao: "!", "!!", "gấp". Thời lượng: "trong 2 tiếng", "trong 30 phút".
QuickParse parseQuickAdd(String input, DateTime now) {
  final text = input.trim();
  final f = foldVi(text);
  final spans = <_Span>[];
  final extra = _Extra();
  void takeM(Match m) => spans.add(_Span(m.start, m.end));
  bool freeM(Match m) => !spans.any((s) => m.start < s.end && m.end > s.start);
  String orig(Match m) => text.substring(m.start, m.end).toLowerCase();

  // Ưu tiên cao.
  var high = false;
  for (final m in RegExp(r'(?<!\S)!{1,3}(?!\S)').allMatches(f)) {
    takeM(m);
    high = true;
  }
  for (final m in RegExp(r'(?<!\p{L})gap(?!\p{L})', unicode: true).allMatches(f)) {
    if (orig(m) == 'gấp') {
      takeM(m);
      high = true;
      break;
    }
  }

  // Thời lượng ("trong 2 tiếng nữa" là thời điểm, không phải thời lượng).
  var duration = 0;
  final dur = RegExp(
          r'(?<!\p{L})trong\s+(?:(\d{1,2})\s*(?:tieng|gio|h)(?:\s*(\d{1,2})\s*(?:phut|p))?|(\d{1,3})\s*(?:phut|p)|(nua)\s*(?:tieng|gio))(?![\p{L}\d])(?!\s*nua(?!\p{L}))',
          unicode: true)
      .firstMatch(f);
  if (dur != null) {
    final minutes = dur.group(4) != null
        ? 30
        : dur.group(3) != null
            ? int.parse(dur.group(3)!)
            : int.parse(dur.group(1)!) * 60 + int.parse(dur.group(2) ?? '0');
    if (minutes >= 5 && minutes <= 12 * 60) {
      takeM(dur);
      duration = minutes;
    }
  }

  // Lặp lại.
  var kind = Repeat.none;
  var interval = 1;
  var mask = 0;
  // Ngày làm việc: "ngày thường", "trừ cuối tuần", "thứ 2 đến thứ 6".
  final work = RegExp(
          r'(?<!\p{L})(?:cac\s+)?(?:ngay thuong|ngay lam viec|ngay trong tuan|tru\s+(?:cuoi tuan|t7\s*,?\s*(?:va\s+)?cn|thu (?:7|bay)\s*,?\s*(?:va\s+)?chu nhat)|(?:tu\s+)?(?:thu\s*(?:2|hai)|t2)\s*(?:den|-|toi)\s*(?:thu\s*(?:6|sau)|t6))(?![\p{L}\d])',
          unicode: true)
      .firstMatch(f);
  if (work != null) {
    takeM(work);
    kind = Repeat.weekly;
    mask = workdaysMask;
  }
  // 5.3 hằng tháng kiểu mới: "thứ 2 đầu tiên mỗi tháng", "thứ 6 cuối cùng hằng tháng",
  // "ngày cuối mỗi tháng", "cuối hằng tháng".
  var monthlyCode = 0;
  final nthM = RegExp(
          r'(?<![\p{L}\d])(?:vao\s+)?(?:(?:thu\s*)?(2|3|4|5|6|7|hai|ba|tu|nam|sau|bay)|t([2-7])|(chu nhat|cn))\s+(dau tien|cuoi cung|cuoi|(?:thu\s*)?([1-4]))\s+(?:cua\s+)?(?:moi|hang)\s+thang(?![\p{L}\d])',
          unicode: true)
      .firstMatch(f);
  if (nthM != null) {
    const names = {'2': 1, 'hai': 1, '3': 2, 'ba': 2, '4': 3, 'tu': 3, '5': 4, 'nam': 4, '6': 5, 'sau': 5, '7': 6, 'bay': 6};
    final wd = nthM.group(3) != null ? 7 : (names[nthM.group(1) ?? nthM.group(2)!] ?? 1);
    final w = nthM.group(4)!;
    final nth = w == 'dau tien' ? 1 : (w.startsWith('cuoi') ? 5 : int.parse(nthM.group(5)!));
    takeM(nthM);
    monthlyCode = monthlyNth(nth, wd);
  } else {
    final lastM = RegExp(r'(?<![\p{L}\d])(?:vao\s+)?(?:ngay\s+)?cuoi\s+(?:moi|hang)\s+thang(?![\p{L}\d])', unicode: true)
        .firstMatch(f);
    if (lastM != null) {
      takeM(lastM);
      monthlyCode = monthlyLastDay;
    }
  }
  if (monthlyCode != 0) {
    kind = Repeat.monthly;
    extra.repeatWord = true;
  }
  // "mỗi ngày", "hằng tuần", "mỗi 2 ngày"; không nhầm "giao hàng ngày mai".
  for (final m in RegExp(
          r'(?<!\p{L})(moi|hang)\s+(?:(\d{1,2})\s+)?(ngay|tuan|thang)(?!\p{L})(?!\s+(?:mai|kia|mot|sau|toi|nay)(?!\p{L}))(?!\s*\d)',
          unicode: true)
      .allMatches(f)) {
    if (!freeM(m)) continue;
    final w = text.substring(m.start, m.start + m.group(1)!.length).toLowerCase();
    if (!{'mỗi', 'hằng', 'hàng', 'moi', 'hang'}.contains(w)) continue;
    takeM(m);
    extra.repeatWord = true;
    interval = int.tryParse(m.group(2) ?? '') ?? 1;
    final unit = switch (m.group(3)) { 'ngay' => Repeat.daily, 'tuan' => Repeat.weekly, _ => Repeat.monthly };
    // "hằng ngày trừ cuối tuần" = các ngày làm việc.
    if (!(kind == Repeat.weekly && mask == workdaysMask && unit == Repeat.daily)) kind = unit;
    break;
  }
  // "mỗi sáng", "mỗi tối" (hằng ngày); "mỗi thứ 2" (hằng tuần). Chỉ lấy chữ "mỗi",
  // phần sau để bước đọc ngày giờ hiểu.
  if (kind == Repeat.none) {
    for (final m in RegExp(r'(?<!\p{L})(moi)\s+(?=(sang|trua|chieu|toi|dem|thu|t[2-7]|chu nhat|cn)(?![\p{L}]))', unicode: true)
        .allMatches(f)) {
      final w = text.substring(m.start, m.start + 3).toLowerCase();
      if (w != 'mỗi' && w != 'moi') continue;
      takeM(m);
      extra.repeatWord = true;
      kind = (m.group(2) == 'thu' || m.group(2) == 'cn' || m.group(2) == 'chu nhat' || m.group(2)!.startsWith('t') && m.group(2) != 'toi' && m.group(2) != 'trua')
          ? Repeat.weekly
          : Repeat.daily;
      break;
    }
  }

  final core = _parseCore(text, f, spans, now, extra);
  if (extra.weekdayMask != 0 && monthlyCode == 0) {
    kind = Repeat.weekly;
    mask = extra.weekdayMask;
  }
  final title = _strip(text, spans);
  final matched = _matched(text, spans);
  var result = core._with(title: title, matched: matched, high: high, durationMin: duration);
  if (kind == Repeat.none) return result;

  // "ngày cuối tháng … hằng tháng" cũng là lặp vào ngày cuối tháng.
  if (kind == Repeat.monthly && monthlyCode == 0 && RegExp(r'cuoi thang').hasMatch(f)) monthlyCode = monthlyLastDay;
  final rule = RepeatRule(
    kind: kind,
    interval: interval < 1 ? 1 : interval,
    weekdays: kind == Repeat.weekly ? mask : (kind == Repeat.monthly ? monthlyCode : 0),
  );
  if (core.ambiguous) return result._with(rule: rule);
  if (monthlyCode != 0) {
    // Mốc là lần gần nhất ở tương lai (tháng này hoặc tháng sau).
    final t = core.due;
    for (var k = 0; k < 3; k++) {
      final y = now.year + (now.month - 1 + k) ~/ 12, mo = (now.month - 1 + k) % 12 + 1;
      final d = DateTime(y, mo, monthlyDayIn(rule, y, mo, 1), t?.hour ?? 9, t?.minute ?? 0);
      if (d.isAfter(now)) {
        return QuickParse(title: title, due: d, matched: matched, rule: rule, high: high, durationMin: duration);
      }
    }
  }
  // Lặp lại cần một mốc: chưa nói giờ thì 9:00; mốc phải ở tương lai và đúng thứ.
  var due = core.due ?? DateTime(now.year, now.month, now.day, 9);
  bool okDay(DateTime d) => kind != Repeat.weekly || mask == 0 || mask & weekdayBit(d.weekday) != 0;
  for (var i = 0; i < 8 && (!due.isAfter(now) || !okDay(due)); i++) {
    due = DateTime(due.year, due.month, due.day + 1, due.hour, due.minute);
  }
  return QuickParse(
    title: title,
    due: due,
    matched: matched,
    rule: rule,
    high: high,
    durationMin: duration,
  );
}

/// Phần đọc ngày giờ (dùng chung danh sách [spans] với phần đọc lặp lại).
QuickParse _parseCore(String text, String f, List<_Span> spans, DateTime now, _Extra extra) {
  void take(Match m) => spans.add(_Span(m.start, m.end));
  bool free(Match m) => !spans.any((s) => m.start < s.end && m.end > s.start);

  // 1. Tương đối: "10 phút nữa", "2 tiếng nữa", "sau 30 phút", "nửa tiếng nữa".
  for (final rel in RegExp(
          r'(?<![\p{L}\d])(?:(sau)\s+)?(?:(\d{1,3})\s*(phut|p|tieng|gio|h)|(nua)\s*(tieng|gio))(\s*nua)?(?![\p{L}\d])',
          unicode: true)
      .allMatches(f)) {
    if (!free(rel)) continue;
    final viaSau = rel.group(1) != null;
    final viaNua = rel.group(6) != null;
    if (!viaSau && !viaNua) continue;
    if (viaSau && !viaNua) {
      // "sau" phải đúng chữ "sau" (không phải "sáu" trong "thứ sáu"), và
      // "sau 2h" còn có thể là "sau 2 giờ chiều": chỉ nhận phút / tiếng / giờ.
      if (text.substring(rel.start, rel.start + 3).toLowerCase() != 'sau') continue;
      if (RegExp(r'(thu|t)\s*$').hasMatch(f.substring(0, rel.start))) continue;
      if (rel.group(3) == 'h') continue;
    }
    final minutes = rel.group(4) != null
        ? 30
        : rel.group(3)!.startsWith('p')
            ? int.parse(rel.group(2)!)
            : int.parse(rel.group(2)!) * 60;
    if (minutes <= 0 || minutes > 7 * 24 * 60) continue;
    take(rel);
    final due = DateTime(now.year, now.month, now.day, now.hour, now.minute).add(Duration(minutes: minutes));
    return QuickParse(title: _strip(text, spans), due: due, matched: _matched(text, spans));
  }

  // 2. Ngày.
  DateTime? day;
  bool explicitDay = false;
  final today = DateTime(now.year, now.month, now.day);
  final date = RegExp(r'(?<![\p{L}\d/])(?:ngay\s+)?(\d{1,2})[/\-.](\d{1,2})(?:[/\-.](\d{2,4}))?(?![\p{L}\d/])', unicode: true)
      .firstMatch(f);
  if (date != null) {
    final d = int.parse(date.group(1)!), mo = int.parse(date.group(2)!);
    var y = date.group(3) == null ? now.year : int.parse(date.group(3)!);
    if (y < 100) y += 2000;
    final cand = DateTime(y, mo, d);
    if (mo >= 1 && mo <= 12 && d >= 1 && cand.month == mo) {
      take(date);
      day = (date.group(3) == null && cand.isBefore(today)) ? DateTime(y + 1, mo, d) : cand;
      explicitDay = true;
    }
  }
  if (day == null) {
    // Chỉ nhận đúng chữ "mai", "hôm nay", "mốt"... (có dấu hoặc gõ không dấu),
    // để "mãi", "này", "một" không bị hiểu nhầm là ngày.
    final rules = <(RegExp, Set<String>, DateTime Function())>[
      (RegExp(r'(?<!\p{L})(hom nay)(?!\p{L})', unicode: true), {'hôm nay', 'hom nay'}, () => today),
      (RegExp(r'(?<!\p{L})(ngay kia|ngay mot|mot)(?!\p{L})', unicode: true),
          {'ngày kia', 'ngay kia', 'ngày mốt', 'ngay mot', 'mốt'}, () => today.add(const Duration(days: 2))),
      (RegExp(r'(?<!\p{L})(ngay mai|mai)(?!\p{L})', unicode: true), {'ngày mai', 'ngay mai', 'mai'},
          () => today.add(const Duration(days: 1))),
    ];
    for (final (re, allowed, fn) in rules) {
      final m = re.allMatches(f).where((m) => free(m) && allowed.contains(text.substring(m.start, m.end).toLowerCase())).firstOrNull;
      if (m != null) {
        take(m);
        day = fn();
        explicitDay = true;
        break;
      }
    }
  }
  if (day == null) {
    // "ngày 15": ngày trong tháng này, đã qua thì tháng sau.
    final dom = RegExp(r'(?<!\p{L})ngay\s+(\d{1,2})(?![\d/\-.:])(?!\s*(?:h|g|gio|phut|p|lan|tieng)(?!\p{L}))', unicode: true)
        .allMatches(f)
        .where(free)
        .firstOrNull;
    if (dom != null) {
      final d = int.parse(dom.group(1)!);
      if (d >= 1 && d <= 31) {
        DateTime inMonth(int y, int m) {
          final last = DateTime(y, m + 1, 0).day;
          return DateTime(y, m, d > last ? last : d);
        }

        var cand = inMonth(now.year, now.month);
        if (cand.isBefore(today)) cand = inMonth(now.year, now.month + 1);
        take(dom);
        day = cand;
        explicitDay = true;
      }
    }
  }
  if (day == null) {
    final rel = RegExp(r'(?<!\p{L})(?:ngay\s+)?(cuoi tuan|cuoi thang|dau thang (?:sau|toi))(?!\p{L})', unicode: true)
        .allMatches(f)
        .where(free)
        .firstOrNull;
    if (rel != null) {
      take(rel);
      explicitDay = true;
      day = switch (rel.group(1)!) {
        // Cuối tuần: thứ Bảy tới (đang thứ Bảy / Chủ nhật thì là hôm nay).
        'cuoi tuan' => now.weekday >= 6 ? today : today.add(Duration(days: 6 - now.weekday)),
        'cuoi thang' => DateTime(now.year, now.month + 1, 0),
        _ => DateTime(now.year, now.month + 1, 1),
      };
    }
  }
  int? weekday;
  if (day == null) {
    final wd = RegExp(r'(?<![\p{L}\d])(?:thu\s*(hai|ba|tu|nam|sau|bay|[2-7])|t([2-7])|(chu nhat|cn))(?![\p{L}\d])', unicode: true)
        .firstMatch(f);
    if (wd != null) {
      take(wd);
      weekday = wd.group(3) != null ? 7 : _weekdayWords[wd.group(1) ?? wd.group(2)]!;
      final next = RegExp(r'^\s*(tuan sau|tuan toi)').firstMatch(f.substring(wd.end));
      var add = (weekday - now.weekday) % 7;
      if (next != null) {
        spans.add(_Span(wd.end, wd.end + next.end));
        add += 7;
      }
      day = today.add(Duration(days: add));
      explicitDay = true;
      // 5.2.1: nhiều thứ: "thứ 3, 5", "thứ 2, 4 và 6", "T3 T5" = lặp hằng tuần vào các thứ đó.
      var mask = weekdayBit(weekday);
      var pos = wd.end;
      final more = RegExp(
          r'^\s*(?:(?:,|va(?!\p{L}))\s*(?:thu\s*|t)?|\s+(?:thu\s*|t))(hai|ba|tu|nam|sau|bay|[2-7]|chu nhat|cn)(?![\p{L}\d])',
          unicode: true);
      while (next == null) {
        final m = more.firstMatch(f.substring(pos));
        if (m == null) break;
        final w = m.group(1)!;
        mask |= weekdayBit(w == 'cn' || w == 'chu nhat' ? 7 : _weekdayWords[w]!);
        spans.add(_Span(pos, pos + m.end));
        pos += m.end;
      }
      if (mask != weekdayBit(weekday)) {
        extra.weekdayMask = mask;
        // Mốc đầu: thứ gần nhất trong các thứ đã nêu (tính từ hôm nay).
        for (var i = 0; i < 7; i++) {
          final d = today.add(Duration(days: i));
          if (mask & weekdayBit(d.weekday) != 0) {
            day = d;
            break;
          }
        }
      }
    }
  }
  if (day == null) {
    // "tuần sau" / "tuần tới" (không nói thứ): thứ Hai tuần sau.
    final ns = RegExp(r'(?<!\p{L})tuan\s+(sau|toi)(?!\p{L})', unicode: true).allMatches(f).where(free).firstOrNull;
    if (ns != null && !(ns.group(1) == 'sau' && text.substring(ns.end - 3, ns.end).toLowerCase() == 'sáu')) {
      take(ns);
      day = today.add(Duration(days: 8 - now.weekday));
      explicitDay = true;
    }
  }

  // 3. Buổi trong ngày.
  int? partStart;
  int? partHourMin, partHourMax;
  const partWords = {'sáng': 'sang', 'trưa': 'trua', 'chiều': 'chieu', 'tối': 'toi', 'đêm': 'dem'};
  final part = RegExp(r'(?<!\p{L})(sang|trua|chieu|toi|dem)(\s+nay)?(?!\p{L})', unicode: true)
      .allMatches(f)
      .where((m) => free(m) && (partWords.containsKey(text.substring(m.start, m.start + m.group(1)!.length).toLowerCase()) ||
          text.substring(m.start, m.start + m.group(1)!.length).toLowerCase() == m.group(1)))
      .firstOrNull;
  // Gõ không dấu ("toi", "sang") trùng với "tôi", "sang": chỉ nhận khi câu có giờ hoặc ngày.
  final partAccented = part != null && partWords.containsKey(text.substring(part.start, part.start + part.group(1)!.length).toLowerCase());
  _Span? partSpan;
  if (part != null) {
    partSpan = _Span(part.start, part.end);
    spans.add(partSpan);
    if (part.group(2) != null && day == null) {
      day = today; // "tối nay", "sáng nay".
      explicitDay = true;
    }
    switch (part.group(1)) {
      case 'sang':
        partStart = 8; partHourMin = 0; partHourMax = 11;
      case 'trua':
        partStart = 12; partHourMin = 11; partHourMax = 13;
      case 'chieu':
        partStart = 15; partHourMin = 12; partHourMax = 18;
      case 'toi':
        partStart = 20; partHourMin = 17; partHourMax = 23;
      case 'dem':
        partStart = 22; partHourMin = 20; partHourMax = 23;
    }
  }

  // 4. Giờ.
  int? hour, minute;
  final time = RegExp(
          r'(?<![\p{L}\d/:])(?:luc\s+)?(\d{1,2})\s*(?:h|g|gio|:)\s*(?:(\d{1,2})\s*(?:p|phut)?)?(?![\p{L}\d])',
          unicode: true)
      .allMatches(f)
      .where(free)
      .firstOrNull;
  if (time != null) {
    final h = int.parse(time.group(1)!);
    final mi = time.group(2) == null ? 0 : int.parse(time.group(2)!);
    if (h <= 23 && mi <= 59) {
      take(time);
      hour = h;
      minute = mi;
    }
  }

  if (part != null && !partAccented && hour == null && (part.group(2) == null) && day == null) {
    spans.remove(partSpan);
    partStart = null;
  } else if (part != null && !partAccented && hour == null && !explicitDay) {
    spans.remove(partSpan);
    partStart = null;
  }
  final hasPart = partStart != null;
  if (hour == null && !hasPart && day == null) {
    return QuickParse(title: text);
  }

  final baseDay = day ?? today;
  List<int> hours;
  if (hour == null) {
    hours = [partStart ?? 9];
    minute = 0;
  } else if (hasPart) {
    var h = hour;
    if (h < 12 && h + 12 >= partHourMin! && h + 12 <= partHourMax! + 1 && !(h >= partHourMin && h <= partHourMax)) {
      h += 12; // "3h chiều" = 15:00, "8h tối" = 20:00.
    }
    hours = [h];
  } else if (hour >= 1 && hour <= 6) {
    hours = [hour, hour + 12]; // "3h": sáng hay chiều? Hỏi lại.
  } else {
    hours = [hour];
  }

  var options = [for (final h in hours) DateTime(baseDay.year, baseDay.month, baseDay.day, h, minute!)];
  if (!explicitDay) {
    // Chỉ nói giờ: nếu giờ đó hôm nay đã qua, đưa thêm lựa chọn ngày mai.
    // 5.2.1: giờ đã qua hôm nay thì hiểu là ngày mai, không hỏi lại.
    final upcoming = options.where((o) => o.isAfter(now)).toList();
    if (upcoming.isEmpty) {
      options = [for (final o in options) DateTime(o.year, o.month, o.day + 1, o.hour, o.minute)];
    } else if (upcoming.length < options.length && hours.length > 1) {
      options = upcoming; // "3h" lúc 10 giờ sáng: chỉ còn 15:00 hôm nay là hợp lý.
    }
  }
  if (hour == null && day != null && !hasPart) {
    // Chỉ có ngày, chưa có giờ: mặc định 9:00, người dùng sửa được.
    options = [DateTime(baseDay.year, baseDay.month, baseDay.day, 9)];
  }
  final title = _strip(text, spans);
  final matched = _matched(text, spans);
  if (options.length == 1) {
    return QuickParse(title: title, due: options.first, matched: matched, past: !options.first.isAfter(now));
  }
  return QuickParse(title: title, candidates: options, matched: matched);
}

/// Gộp các đoạn chồng lên nhau (sắp theo vị trí bắt đầu).
List<_Span> _merged(List<_Span> spans) {
  final sorted = [...spans]..sort((a, b) => a.start.compareTo(b.start));
  final out = <_Span>[];
  for (final s in sorted) {
    if (out.isNotEmpty && s.start < out.last.end) {
      if (s.end > out.last.end) out[out.length - 1] = _Span(out.last.start, s.end);
    } else {
      out.add(s);
    }
  }
  return out;
}

String _matched(String text, List<_Span> spans) =>
    _merged(spans).map((s) => text.substring(s.start, s.end).trim()).join(' ');

String _strip(String text, List<_Span> spans) {
  final sorted = _merged(spans).reversed;
  var t = text;
  for (final s in sorted) {
    t = t.replaceRange(s.start, s.end, ' ');
  }
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  // Bỏ từ nối còn sót ở cuối: "Họp nhóm vào" → "Họp nhóm".
  // 5.2.1: không bỏ "ngày" nữa ("uống thuốc mỗi ngày" từng bị cắt thành "uống thuốc mỗi").
  final tail = RegExp(r'(\s+(vào|vao|lúc|luc|-|,))+$', caseSensitive: false);
  t = t.replaceAll(tail, '').trim();
  // Dấu phẩy mồ côi sau khi bỏ phần ngày giờ: "gym , 5" → "gym 5".
  t = t.replaceAll(RegExp(r'\s+,(?=\s|$)'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
  t = t.replaceAll(RegExp(r'^[-,:\s]+|[-,:\s]+$'), '');
  return t.isEmpty ? text.trim() : t;
}

/// Viết hoa chữ đầu (dùng cho câu đọc từ giọng nói: "họp nhóm" → "Họp nhóm").
String capitalizeFirst(String s) {
  final t = s.trimLeft();
  if (t.isEmpty) return s;
  return t[0].toUpperCase() + t.substring(1);
}

/// Tách nhanh một đoạn ghi chú / tin nhắn / câu nói nhiều ý (Brain Dump 100% offline)
/// thành danh sách nhiều việc đã nhận diện sẵn giờ, lặp lại và ưu tiên.
///
/// - Tự tách theo xuống dòng, dấu chấm phẩy (`;`), hoặc gạch đầu dòng (`-`, `•`, `1.`).
/// - Chỉ tách theo dấu phẩy (`,`) khi có ít nhất 2 ý có yếu tố thời gian/lặp
///   để không tách nhầm danh sách mua đồ kiểu "Mua trứng, sữa, bánh mì".
List<QuickParse> parseBrainDump(String input, DateTime now) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return const [];

  // 1. Tách mạnh theo xuống dòng hoặc dấu chấm phẩy.
  var rawParts = trimmed
      .split(RegExp(r'[\n;]+'))
      .map((s) => s.replaceFirst(RegExp(r'^\s*(?:[-•*]|\d+[.)])\s*'), '').trim())
      .where((s) => s.isNotEmpty)
      .toList();

  // 2. Nếu là 1 dòng duy nhất nhưng có dấu phẩy và nhiều mốc giờ ("8h họp, 10h nộp bài, chiều 4h đi chợ").
  if (rawParts.length == 1 && trimmed.contains(',')) {
    final commaParts = trimmed
        .split(RegExp(r'\s*,\s*'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    // Không tách "thứ 2, 4, 6" (một việc lặp nhiều thứ) hay phần chỉ có số.
    final whole = parseQuickAdd(trimmed, now);
    final multiDay = whole.rule.kind == Repeat.weekly && _bitCount(whole.rule.weekdays) >= 2;
    final allWords = commaParts.every((c) => RegExp(r'[^\d\s]').hasMatch(c));
    if (commaParts.length >= 2 && !multiDay && allWords) {
      final parsedComma = [for (final c in commaParts) parseQuickAdd(c, now)];
      final withTime = parsedComma.where((p) => p.hasTime || p.rule.repeats).length;
      if (withTime >= 2) {
        return [
          for (final p in parsedComma)
            if (p.title.trim().isNotEmpty) p._with(title: capitalizeFirst(p.title)),
        ];
      }
    }
  }

  if (rawParts.length < 2) return const [];
  return [
    for (final part in rawParts)
      if (part.isNotEmpty)
        () {
          final p = parseQuickAdd(part, now);
          return p._with(title: capitalizeFirst(p.title));
        }(),
  ];
}

int _bitCount(int v) {
  var n = 0;
  for (var x = v; x > 0; x >>= 1) {
    n += x & 1;
  }
  return n;
}
