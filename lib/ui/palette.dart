import 'package:material_ui/material_ui.dart';

/// 5.1 — Hệ thống giao diện 2.0: chủ đề màu.
///
/// Mỗi chủ đề là một bộ màu pastel quanh một màu chủ đạo. Vai trò màu cố định
/// cho mọi chủ đề:
///  * primary  — màu chủ đạo (nút chính, tab đang chọn, thẻ "Tiếp theo");
///  * mint     — trạng thái đã xong;
///  * accent   — đào / san hô, điểm nhấn (ưu tiên cao, đếm ngược);
///  * đỏ       — chỉ dùng cho lỗi và quá hạn (lấy từ ColorScheme.error).
@immutable
class AppPalette {
  final String id;
  final String name;

  /// Màu chủ đạo ở chế độ sáng / tối (bản tối sáng hơn để đủ tương phản).
  final Color primary;
  final Color primaryDark;
  final Color accent;
  final Color accentDark;
  final Color mint;
  final Color mintDark;

  /// Nền trang: kem pha chút màu chủ đạo (sáng) / xám than ấm (tối).
  final Color background;
  final Color backgroundDark;

  /// 5.4.1: màu thẻ (bề mặt các thẻ việc, tấm trượt) do người dùng chọn;
  /// null = tự tính từ nền như trước.
  final Color? card;
  final Color? cardDark;

  /// Chủ đề "Đêm" luôn hiện tối bất kể cài đặt sáng/tối (trừ khi người dùng
  /// chọn hẳn chế độ Sáng).
  final bool prefersDark;

  const AppPalette({
    required this.id,
    required this.name,
    required this.primary,
    required this.primaryDark,
    this.accent = const Color(0xFFD9613F),
    this.accentDark = const Color(0xFFFFB3A1),
    this.mint = const Color(0xFF13795B),
    this.mintDark = const Color(0xFF7FE0C2),
    this.background = const Color(0xFFF8F6FB),
    this.backgroundDark = const Color(0xFF1C1B22),
    this.card,
    this.cardDark,
    this.prefersDark = false,
  });

  Color primaryFor(bool dark) => dark ? primaryDark : primary;
  Color accentFor(bool dark) => dark ? accentDark : accent;
  Color mintFor(bool dark) => dark ? mintDark : mint;
  Color backgroundFor(bool dark) => dark ? backgroundDark : background;
  Color? cardFor(bool dark) => dark ? cardDark : card;

  // So mọi màu (5.4.1): sửa màu nhấn / nền của chủ đề đang dùng phải vẽ lại app.
  @override
  bool operator ==(Object other) =>
      other is AppPalette &&
      other.id == id &&
      other.name == name &&
      other.primary == primary &&
      other.primaryDark == primaryDark &&
      other.accent == accent &&
      other.accentDark == accentDark &&
      other.mint == mint &&
      other.mintDark == mintDark &&
      other.background == background &&
      other.backgroundDark == backgroundDark &&
      other.card == card &&
      other.cardDark == cardDark &&
      other.prefersDark == prefersDark;

  @override
  int get hashCode => Object.hash(
      id, name, primary, primaryDark, accent, accentDark, mint, mintDark, background, backgroundDark, card, cardDark, prefersDark);

  /// Giữ tương thích với cài đặt "seed" của các bản trước.
  int get seed => primary.toARGB32();

  AppPalette copyWith({Color? primary, Color? primaryDark, String? id, String? name}) => AppPalette(
        id: id ?? this.id,
        name: name ?? this.name,
        primary: primary ?? this.primary,
        primaryDark: primaryDark ?? this.primaryDark,
        accent: accent,
        accentDark: accentDark,
        mint: mint,
        mintDark: mintDark,
        background: background,
        backgroundDark: backgroundDark,
        card: card,
        cardDark: cardDark,
        prefersDark: prefersDark,
      );
}

/// Chủ đề mặc định: xanh tím ReminderT.
const paletteIndigo = AppPalette(
  id: 'indigo',
  name: 'Xanh tím',
  primary: Color(0xFF5B4BDB),
  primaryDark: Color(0xFFB4A8FF),
);

const appPalettes = <AppPalette>[
  paletteIndigo,
  AppPalette(
    id: 'tre',
    name: 'Tre xanh',
    primary: Color(0xFF2E7D5B),
    primaryDark: Color(0xFF8ED9B4),
    mint: Color(0xFF13795B),
    background: Color(0xFFF5F8F3),
  ),
  AppPalette(
    id: 'lavender',
    name: 'Lavender',
    primary: Color(0xFF7A5BD6),
    primaryDark: Color(0xFFCDB9FF),
    background: Color(0xFFF9F6FD),
  ),
  AppPalette(
    id: 'dao',
    name: 'Đào',
    primary: Color(0xFFB04A28),
    primaryDark: Color(0xFFFFB59B),
    accent: Color(0xFF6A5AE0),
    accentDark: Color(0xFFB4A8FF),
    background: Color(0xFFFCF7F4),
  ),
  AppPalette(
    id: 'bien',
    name: 'Biển',
    primary: Color(0xFF1C6EA4),
    primaryDark: Color(0xFF94CCF5),
    background: Color(0xFFF4F8FB),
  ),
  AppPalette(
    id: 'dem',
    name: 'Đêm',
    primary: Color(0xFF4B4FC8),
    primaryDark: Color(0xFFA9B0FF),
    background: Color(0xFFF4F4FA),
    backgroundDark: Color(0xFF17171E),
    prefersDark: true,
  ),
];

/// Mã chủ đề đặc biệt: lấy màu theo hình nền (Material You, Android 12+).
const dynamicPaletteId = 'dynamic';

AppPalette? paletteById(String? id) {
  for (final p in appPalettes) {
    if (p.id == id) return p;
  }
  return null;
}

/// Chủ đề tương ứng với "seed" của bản 5.0 trở về trước.
AppPalette paletteFromSeed(int seed) {
  for (final p in appPalettes) {
    if (p.seed == seed) return p;
  }
  return switch (seed) {
    0xFF2457C5 => paletteById('bien')!, // Xanh dương cũ.
    0xFF13987A => paletteById('tre')!, // Mint cũ.
    0xFFD8643C => paletteById('dao')!,
    0xFF8A6FE8 => paletteById('lavender')!,
    _ => paletteIndigo,
  };
}

/// Chủ đề "Màu theo hình nền" dựng từ màu hệ thống ([light], [dark] là màu
/// nhấn chính của Android ở hai chế độ).
AppPalette dynamicPalette(Color light, Color dark) =>
    paletteIndigo.copyWith(id: dynamicPaletteId, name: 'Theo hình nền', primary: light, primaryDark: dark);

/// Tỉ lệ tương phản WCAG giữa hai màu.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Chủ đề mùa (tuỳ chọn): chỉ đổi màu nhấn và minh hoạ gấu trúc.
enum Season { none, tet, trungThu, noel }

String seasonName(Season s) => switch (s) {
      Season.none => 'Không',
      Season.tet => 'Tết',
      Season.trungThu => 'Trung thu',
      Season.noel => 'Giáng sinh',
    };

/// Màu nhấn theo mùa (thay màu đào), sáng / tối.
(Color, Color)? seasonAccent(Season s) => switch (s) {
      Season.none => null,
      Season.tet => (const Color(0xFFB7700B), const Color(0xFFFFD27A)), // Vàng mai (đỏ chỉ dành cho lỗi).
      Season.trungThu => (const Color(0xFFB4561B), const Color(0xFFFFBE8C)), // Cam đèn lồng.
      Season.noel => (const Color(0xFF1E7A46), const Color(0xFF8EDBAE)),
    };
