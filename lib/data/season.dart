import '../ui/palette.dart';
import 'lunar.dart';

/// Mùa lễ đang diễn ra vào ngày [d] (cho chủ đề mùa tự động).
///  * Tết: 23 tháng Chạp đến hết mùng 10 tháng Giêng (âm lịch).
///  * Trung thu: 1 đến 16 tháng 8 âm lịch.
///  * Giáng sinh: 15 đến 26 tháng 12 dương lịch.
Season seasonFor(DateTime d) {
  if (d.month == 12 && d.day >= 15 && d.day <= 26) return Season.noel;
  final l = solarToLunar(d);
  if (!l.leap && ((l.month == 12 && l.day >= 23) || (l.month == 1 && l.day <= 10))) return Season.tet;
  if (!l.leap && l.month == 8 && l.day <= 16) return Season.trungThu;
  return Season.none;
}

/// Cài đặt "season": off (mặc định), auto (theo ngày), hoặc chọn hẳn một mùa.
Season resolveSeason(String? setting, DateTime now) => switch (setting) {
      'auto' => seasonFor(now),
      'tet' => Season.tet,
      'trungthu' => Season.trungThu,
      'noel' => Season.noel,
      _ => Season.none,
    };
