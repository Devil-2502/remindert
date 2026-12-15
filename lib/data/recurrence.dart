/// Lịch lặp: tính các lần lặp theo mốc gốc, giờ địa phương.
///
/// Quy ước:
/// * Mọi lần lặp được tính từ [RepeatRule] + mốc gốc (anchor), không tính
///   nối tiếp từ lần trước, nên ngày gốc luôn được giữ: 31/01 → 28/02 → 31/03.
/// * Lần thứ 0 là lần đầu tiên không sớm hơn mốc gốc.
/// * [RepeatRule.until] tính tới hết ngày đó; [RepeatRule.count] là tổng số lần.
library;

/// Kiểu lặp lại của một việc.
enum Repeat { none, daily, weekly, monthly }

const repeatLabels = {
  Repeat.none: 'Không lặp',
  Repeat.daily: 'Hằng ngày',
  Repeat.weekly: 'Hằng tuần',
  Repeat.monthly: 'Hằng tháng',
};

/// Thứ trong tuần dạng bitmask: thứ Hai = 1, thứ Ba = 2, … Chủ nhật = 64.
int weekdayBit(int weekday) => 1 << (weekday - 1);
const workdaysMask = 0x1F; // Thứ Hai → thứ Sáu.

/// 5.3: kiểu hằng tháng, lưu trong [RepeatRule.weekdays] (cột này trước chỉ
/// dùng cho hằng tuần, nên không cần đổi cơ sở dữ liệu):
/// * 0: cùng ngày với mốc gốc (như cũ).
/// * [monthlyLastDay]: ngày cuối tháng.
/// * `nth * 8 + thứ` (thứ Hai = 1 … Chủ nhật = 7; nth 1–4, 5 = cuối cùng):
///   ví dụ thứ Hai đầu tiên = 9, thứ Sáu cuối cùng = 45. Dùng [monthlyNth].
const monthlyLastDay = -1;
int monthlyNth(int nth, int weekday) => nth * 8 + weekday;
const nthNames = ['', 'đầu tiên', 'tuần thứ 2', 'tuần thứ 3', 'tuần thứ 4', 'cuối cùng'];
const nthShort = ['', 'đầu', 'tuần 2', 'tuần 3', 'tuần 4', 'cuối'];

/// Ngày của tháng cho [rule] hằng tháng; [anchorDay] dùng khi lặp theo ngày.
int monthlyDayIn(RepeatRule rule, int year, int month, int anchorDay) {
  final last = DateTime(year, month + 1, 0).day;
  final w = rule.weekdays;
  if (w == monthlyLastDay) return last;
  if (w > 0) {
    final nth = w ~/ 8, wd = w % 8;
    if (nth == 5) {
      final lastWd = DateTime(year, month, last).weekday;
      return last - (lastWd - wd + 7) % 7;
    }
    final first = DateTime(year, month, 1).weekday;
    return 1 + (wd - first + 7) % 7 + (nth - 1) * 7;
  }
  return anchorDay < last ? anchorDay : last;
}

const weekdayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
const weekdayLong = ['thứ Hai', 'thứ Ba', 'thứ Tư', 'thứ Năm', 'thứ Sáu', 'thứ Bảy', 'Chủ nhật'];

/// Quy tắc lặp.
class RepeatRule {
  final Repeat kind;
  final int interval; // Mỗi N ngày / tuần / tháng (N ≥ 1).
  final int weekdays; // Hằng tuần: các thứ (0 = thứ của mốc gốc). Hằng tháng: xem [monthlyLastDay].
  final DateTime? until; // Ngày kết thúc (tính cả ngày đó).
  final int? count; // Tổng số lần lặp.

  const RepeatRule({
    this.kind = Repeat.none,
    this.interval = 1,
    this.weekdays = 0,
    this.until,
    this.count,
  });

  static const none = RepeatRule();

  bool get repeats => kind != Repeat.none;

  RepeatRule copyWith({
    Repeat? kind,
    int? interval,
    int? weekdays,
    DateTime? until,
    bool clearUntil = false,
    int? count,
    bool clearCount = false,
  }) =>
      RepeatRule(
        kind: kind ?? this.kind,
        interval: interval ?? this.interval,
        weekdays: weekdays ?? this.weekdays,
        until: clearUntil ? null : (until ?? this.until),
        count: clearCount ? null : (count ?? this.count),
      );

  @override
  bool operator ==(Object other) =>
      other is RepeatRule &&
      other.kind == kind &&
      other.interval == interval &&
      other.weekdays == weekdays &&
      other.until == until &&
      other.count == count;

  @override
  int get hashCode => Object.hash(kind, interval, weekdays, until, count);

  /// Các thứ dùng cho lịch hằng tuần (mặc định là thứ của mốc gốc).
  int maskFor(DateTime anchor) => weekdays == 0 ? weekdayBit(anchor.weekday) : weekdays;

  /// Câu mô tả, ví dụ "lặp vào thứ Hai và thứ Tư, đến 31/12".
  String describe(DateTime anchor) {
    if (!repeats) return 'không lặp';
    final n = interval < 1 ? 1 : interval;
    String base;
    switch (kind) {
      case Repeat.daily:
        base = n == 1 ? 'lặp hằng ngày' : 'lặp mỗi $n ngày';
      case Repeat.weekly:
        final mask = maskFor(anchor);
        final days = [for (var d = 1; d <= 7; d++) if (mask & weekdayBit(d) != 0) d];
        final every = n == 1 ? '' : 'mỗi $n tuần, ';
        if (mask == workdaysMask) {
          base = 'lặp ${every}vào các ngày làm việc';
        } else if (mask == 0x7F) {
          base = n == 1 ? 'lặp hằng ngày' : 'lặp ${every}mọi ngày';
        } else {
          base = 'lặp ${every}vào ${_joinVi([for (final d in days) weekdayLong[d - 1]])}';
        }
      case Repeat.monthly:
        final day = anchor.day;
        final w = weekdays;
        final dayText = w == monthlyLastDay
            ? 'ngày cuối tháng'
            : w > 0
                ? '${weekdayLong[w % 8 - 1]} ${nthNames[w ~/ 8]}'
                : day >= 29
                    ? 'ngày $day (tháng ngắn hơn dùng ngày cuối tháng)'
                    : 'ngày $day';
        base = n == 1 ? 'lặp hằng tháng vào $dayText' : 'lặp mỗi $n tháng vào $dayText';
      case Repeat.none:
        base = 'không lặp';
    }
    final end = [
      if (until != null) 'đến ${_dmy(until!)}',
      if (count != null) 'tổng $count lần',
    ];
    return end.isEmpty ? base : '$base, ${end.join(', ')}';
  }
}

String _joinVi(List<String> items) {
  if (items.length <= 1) return items.join();
  return '${items.sublist(0, items.length - 1).join(', ')} và ${items.last}';
}

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Cộng [months] tháng vào [anchor]; nếu ngày không tồn tại trong tháng đích
/// (ví dụ 31/02) thì dùng ngày cuối tháng. Luôn tính từ ngày gốc nên
/// 31/01 → 28/02 → 31/03 (không bị kẹt ở ngày 28).
DateTime addMonthsClamped(DateTime anchor, int months) {
  final total = anchor.month - 1 + months;
  final year = anchor.year + (total ~/ 12);
  final month = total % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = anchor.day < lastDay ? anchor.day : lastDay;
  return DateTime(year, month, day, anchor.hour, anchor.minute);
}

/// Một lần lặp: thời điểm và số thứ tự (bắt đầu từ 0).
typedef Slot = ({DateTime at, int index});

DateTime _day(DateTime anchor, int addDays) =>
    DateTime(anchor.year, anchor.month, anchor.day + addDays, anchor.hour, anchor.minute);

/// Sinh các lần lặp theo thứ tự, bắt đầu gần [hint] để không phải chạy từ đầu
/// khi lịch đã kéo dài nhiều năm. Không xét [RepeatRule.until] / [RepeatRule.count].
Iterable<Slot> _slots(DateTime anchor, RepeatRule rule, DateTime hint) sync* {
  final n = rule.interval < 1 ? 1 : rule.interval;
  switch (rule.kind) {
    case Repeat.none:
      yield (at: anchor, index: 0);
    case Repeat.daily:
      final days = DateTime(hint.year, hint.month, hint.day)
          .difference(DateTime(anchor.year, anchor.month, anchor.day))
          .inDays;
      var k = days ~/ n - 2;
      if (k < 0) k = 0;
      while (true) {
        yield (at: _day(anchor, n * k), index: k);
        k++;
      }
    case Repeat.monthly:
      if (rule.weekdays == 0) {
        final months = (hint.year - anchor.year) * 12 + hint.month - anchor.month;
        var k = months ~/ n - 2;
        if (k < 0) k = 0;
        while (true) {
          yield (at: addMonthsClamped(anchor, n * k), index: k);
          k++;
        }
      }
      // 5.3: ngày cuối tháng / thứ N của tháng. Tháng của mốc gốc chỉ tính nếu
      // ngày đó không sớm hơn mốc gốc.
      DateTime at(int k) {
        final total = anchor.month - 1 + n * k;
        final y = anchor.year + total ~/ 12, m = total % 12 + 1;
        return DateTime(y, m, monthlyDayIn(rule, y, m, anchor.day), anchor.hour, anchor.minute);
      }
      final skip0 = at(0).isBefore(anchor) ? 1 : 0;
      final months = (hint.year - anchor.year) * 12 + hint.month - anchor.month;
      var k = months ~/ n - 2;
      if (k < skip0) k = skip0;
      while (true) {
        yield (at: at(k), index: k - skip0);
        k++;
      }
    case Repeat.weekly:
      final mask = rule.maskFor(anchor);
      final perWeek = [for (var d = 1; d <= 7; d++) if (mask & weekdayBit(d) != 0) d];
      final weekStart = _day(anchor, -(anchor.weekday - 1)); // Thứ Hai của tuần chứa mốc gốc.
      // Số lần trong tuần đầu (chỉ tính các ngày không sớm hơn mốc gốc).
      final firstWeek = perWeek.where((d) => d >= anchor.weekday).length;
      final weeks = DateTime(hint.year, hint.month, hint.day)
          .difference(DateTime(weekStart.year, weekStart.month, weekStart.day))
          .inDays ~/ 7;
      var j = weeks ~/ n - 2; // Chỉ số khối tuần (mỗi khối cách nhau n tuần).
      if (j < 0) j = 0;
      var index = j == 0 ? 0 : firstWeek + (j - 1) * perWeek.length;
      while (true) {
        for (final d in perWeek) {
          if (j == 0 && d < anchor.weekday) continue;
          yield (at: _day(weekStart, j * n * 7 + d - 1), index: index);
          index++;
        }
        j++;
      }
  }
}

bool _withinEnd(RepeatRule rule, Slot s) {
  final until = rule.until;
  if (until != null && s.at.isAfter(DateTime(until.year, until.month, until.day, 23, 59, 59))) return false;
  final count = rule.count;
  if (count != null && s.index >= count) return false;
  return true;
}

/// Lần lặp đầu tiên sau [after] (không tính đúng [after]), hoặc null nếu lịch đã kết thúc.
Slot? slotAfter(DateTime anchor, RepeatRule rule, DateTime after) {
  if (!rule.repeats) return null;
  for (final s in _slots(anchor, rule, after)) {
    if (!_withinEnd(rule, s)) return null;
    if (s.at.isAfter(after)) return s;
  }
  return null;
}

/// Lần lặp mới nhất không muộn hơn [time] (dùng khi dồn việc bị lỡ), hoặc null.
Slot? latestSlotAtOrBefore(DateTime anchor, RepeatRule rule, DateTime time) {
  if (!rule.repeats) return null;
  Slot? last;
  for (final s in _slots(anchor, rule, time)) {
    if (s.at.isAfter(time) || !_withinEnd(rule, s)) break;
    last = s;
  }
  return last;
}

/// Lần thứ [k] (tiện cho kiểm thử).
DateTime occurrenceOf(DateTime anchor, Repeat repeat, int k) {
  final rule = RepeatRule(kind: repeat);
  for (final s in _slots(anchor, rule, anchor)) {
    if (s.index == k) return s.at;
  }
  throw StateError('unreachable');
}
