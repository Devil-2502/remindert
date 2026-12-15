import 'database.dart';
import 'lunar.dart';

/// Sự kiện đếm ngược: sinh nhật, ngày giỗ (âm lịch), kỳ thi, chuyến đi…
class Countdown {
  final int? id;
  final String name;
  final String icon;
  final int? year; // null với sự kiện lặp hằng năm không cần năm gốc.
  final int month;
  final int day;
  final bool lunar;
  final bool leap; // Tháng nhuận (chỉ với âm lịch).
  final bool yearly;
  final List<int> remind; // Nhắc trước bao nhiêu ngày (1, 7).
  final bool onToday; // Hiện trên Hôm nay.
  final DateTime createdAt;

  const Countdown({
    this.id,
    required this.name,
    this.icon = 'cake',
    this.year,
    required this.month,
    required this.day,
    this.lunar = false,
    this.leap = false,
    this.yearly = true,
    this.remind = const [],
    this.onToday = true,
    required this.createdAt,
  });

  Countdown copyWith({
    int? id,
    String? name,
    String? icon,
    int? year,
    bool clearYear = false,
    int? month,
    int? day,
    bool? lunar,
    bool? leap,
    bool? yearly,
    List<int>? remind,
    bool? onToday,
  }) =>
      Countdown(
        id: id ?? this.id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        year: clearYear ? null : (year ?? this.year),
        month: month ?? this.month,
        day: day ?? this.day,
        lunar: lunar ?? this.lunar,
        leap: leap ?? this.leap,
        yearly: yearly ?? this.yearly,
        remind: remind ?? this.remind,
        onToday: onToday ?? this.onToday,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'year': year,
        'month': month,
        'day': day,
        'lunar': lunar ? 1 : 0,
        'leap': leap ? 1 : 0,
        'yearly': yearly ? 1 : 0,
        'remind': remind.join(','),
        'on_today': onToday ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
      };

  factory Countdown.fromMap(Map<String, Object?> m) => Countdown(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: (m['icon'] as String?) ?? 'cake',
        year: m['year'] as int?,
        month: m['month'] as int,
        day: m['day'] as int,
        lunar: m['lunar'] == 1,
        leap: m['leap'] == 1,
        yearly: m['yearly'] != 0,
        remind: [
          for (final p in ((m['remind'] as String?) ?? '').split(','))
            if (int.tryParse(p.trim()) case final n? when n > 0 && n <= 60) n,
        ],
        onToday: m['on_today'] != 0,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
      );

  /// Ngày (dương lịch) của lần tới, tính từ [now]. Sự kiện một lần đã qua thì
  /// trả về chính ngày đó (số ngày còn lại sẽ âm).
  DateTime nextDate(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    if (yearly) {
      if (lunar) return nextLunarAnniversary(day, month, today, leap: leap);
      for (var y = today.year; y <= today.year + 1; y++) {
        final d = _solar(y);
        if (!d.isBefore(today)) return d;
      }
      return _solar(today.year + 1);
    }
    final y = year ?? today.year;
    if (lunar) return lunarToSolar(day, month, y, leap: leap) ?? lunarAnniversary(day, month, y, leap: leap);
    return _solar(y);
  }

  /// Ngày dương trong năm [y]; 29/2 vào năm không nhuận thì dùng 28/2.
  DateTime _solar(int y) {
    final last = DateTime(y, month + 1, 0).day;
    return DateTime(y, month, day > last ? last : day);
  }

  int daysLeft(DateTime now) => nextDate(now).difference(DateTime(now.year, now.month, now.day)).inDays;

  /// Tuổi / số năm (nếu biết năm gốc) vào lần tới.
  int? yearsAt(DateTime now) {
    final y = year;
    if (y == null || !yearly) return null;
    final next = nextDate(now);
    final n = (lunar ? solarToLunar(next).year : next.year) - y;
    return n > 0 ? n : null;
  }

  /// Các lần nhắc (8:00 sáng, trước [remind] ngày) còn ở tương lai.
  List<(int slot, int days, DateTime at)> reminderTimes(DateTime now) {
    final d = nextDate(now);
    return [
      for (final (i, n) in remind.take(2).indexed)
        if (DateTime(d.year, d.month, d.day - n, 8) case final at when at.isAfter(now)) (i, n, at),
    ];
  }

  String describeDate() {
    if (lunar) return '$day/$month${leap ? ' nhuận' : ''} âm lịch${yearly ? ', hằng năm' : (year != null ? '/$year' : '')}';
    return '$day/$month${yearly ? ', hằng năm' : (year != null ? '/$year' : '')}';
  }
}

/// Chữ ngắn cho số ngày còn lại.
String daysLeftLabel(int n) {
  if (n == 0) return 'Hôm nay';
  if (n == 1) return 'Ngày mai';
  if (n > 0) return 'Còn $n ngày';
  return 'Đã qua ${-n} ngày';
}

/// Mã thông báo nhắc đếm ngược (2 mốc mỗi sự kiện).
int countdownNotificationId(int id, int slot) => 1600000000 + id * 2 + slot;

extension CountdownDb on AppDatabase {
  Future<List<Countdown>> getCountdowns() async {
    final rows = await (await db).query('countdowns', orderBy: 'id');
    return rows.map(Countdown.fromMap).toList();
  }

  Future<Countdown> saveCountdown(Countdown c) async {
    final d = await db;
    final map = c.toMap()..remove('id');
    if (c.id == null) return c.copyWith(id: await d.insert('countdowns', map));
    await d.update('countdowns', map, where: 'id = ?', whereArgs: [c.id]);
    return c;
  }

  Future<void> deleteCountdown(int id) async => (await db).delete('countdowns', where: 'id = ?', whereArgs: [id]);
}
