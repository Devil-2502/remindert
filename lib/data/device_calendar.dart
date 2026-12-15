import 'package:flutter/foundation.dart';

/// 5.2: sự kiện trong lịch của điện thoại (Google Calendar và các lịch khác
/// đã đồng bộ trên máy). Chỉ đọc: ReminderT không sửa, không xoá và không gửi
/// sự kiện đi đâu cả. Không cần đăng nhập Google hay khoá API nào.
@immutable
class DeviceEvent {
  final String id;
  final String title;
  final DateTime start;

  /// Lúc kết thúc (không tính). Sự kiện cả ngày: nửa đêm ngày sau ngày cuối.
  final DateTime end;
  final bool allDay;

  /// Màu của sự kiện / lịch (ARGB), nếu có.
  final int? color;
  final String calendar;
  final String location;

  const DeviceEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.color,
    this.calendar = '',
    this.location = '',
  });

  /// Từ dữ liệu phía Android. Sự kiện cả ngày được lưu theo giờ UTC (nửa đêm
  /// UTC), nên đổi về đúng ngày theo lịch, không lệch theo múi giờ.
  static DeviceEvent? fromMap(Map<Object?, Object?> m) {
    final begin = (m['begin'] as num?)?.toInt();
    final finish = (m['end'] as num?)?.toInt();
    if (begin == null) return null;
    final allDay = m['allDay'] == true;
    DateTime at(int ms) {
      if (!allDay) return DateTime.fromMillisecondsSinceEpoch(ms);
      final u = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      return DateTime(u.year, u.month, u.day);
    }

    final start = at(begin);
    var end = finish == null ? start : at(finish);
    if (!end.isAfter(start)) end = allDay ? DateTime(start.year, start.month, start.day + 1) : start;
    final title = (m['title'] as String?)?.trim() ?? '';
    return DeviceEvent(
      id: '${m['id'] ?? ''}@$begin',
      title: title.isEmpty ? '(Không có tiêu đề)' : title,
      start: start,
      end: end,
      allDay: allDay,
      color: (m['color'] as num?)?.toInt(),
      calendar: (m['calendar'] as String?) ?? '',
      location: (m['location'] as String?) ?? '',
    );
  }

  /// Sự kiện có diễn ra (một phần) trong ngày [day] không.
  bool onDay(DateTime day) {
    final from = DateTime(day.year, day.month, day.day);
    final to = DateTime(day.year, day.month, day.day + 1);
    if (start == end) return !start.isBefore(from) && start.isBefore(to);
    return start.isBefore(to) && end.isAfter(from);
  }

  /// Có giờ cụ thể và bắt đầu trong ngày [day] (để vẽ trên dòng thời gian).
  bool timedOn(DateTime day) =>
      !allDay && start.year == day.year && start.month == day.month && start.day == day.day;
}

/// Sự kiện trong ngày [day]: cả ngày trước, rồi theo giờ bắt đầu.
List<DeviceEvent> eventsOnDay(Iterable<DeviceEvent> all, DateTime day) {
  final out = all.where((e) => e.onDay(day)).toList()
    ..sort((a, b) {
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      final c = a.start.compareTo(b.start);
      return c != 0 ? c : a.title.compareTo(b.title);
    });
  return out;
}

/// Đọc sự kiện của máy theo từng tháng và giữ lại trong bộ nhớ. Gọi
/// [eventsOn] trong lúc vẽ là đủ: tháng chưa có thì tự đọc rồi báo vẽ lại.
class DeviceCalendar extends ChangeNotifier {
  DeviceCalendar(this._fetch);

  /// Đọc thô các sự kiện trong khoảng [from, to). Null = không đọc được
  /// (chưa cấp quyền hoặc không phải Android).
  final Future<List<Map<Object?, Object?>>?> Function(DateTime from, DateTime to) _fetch;

  final _months = <int, List<DeviceEvent>>{};
  final _loading = <int>{};

  /// Lần đọc gần nhất thất bại (thường là do quyền đọc lịch bị thu hồi).
  bool failed = false;

  static int _key(DateTime d) => d.year * 100 + d.month;

  List<DeviceEvent> eventsOn(DateTime day) {
    final list = _months[_key(day)];
    if (list == null) {
      _load(day);
      return const [];
    }
    return eventsOnDay(list, day);
  }

  /// Đã đọc xong tháng chứa [day] chưa (để phân biệt "chưa có" và "trống").
  bool hasMonth(DateTime day) => _months.containsKey(_key(day));

  Future<void> _load(DateTime day) async {
    final key = _key(day);
    if (_loading.contains(key)) return;
    _loading.add(key);
    // Đọc rộng hơn tháng một tuần mỗi bên, để sự kiện kéo dài qua ranh giới
    // tháng vẫn hiện đúng.
    final from = DateTime(day.year, day.month, 1 - 7);
    final to = DateTime(day.year, day.month + 1, 1 + 7);
    try {
      final rows = await _fetch(from, to);
      failed = rows == null;
      _months[key] = [
        for (final r in rows ?? const <Map<Object?, Object?>>[]) ?DeviceEvent.fromMap(r),
      ];
    } catch (e) {
      debugPrint('Không đọc được lịch trên máy: $e');
      failed = true;
      _months[key] = const [];
    } finally {
      _loading.remove(key);
    }
    notifyListeners();
  }

  /// Quên dữ liệu đã đọc (khi quay lại app, lịch có thể đã đổi).
  void clear() {
    if (_months.isEmpty) return;
    _months.clear();
    notifyListeners();
  }
}
