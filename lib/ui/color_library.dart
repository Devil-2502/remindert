import 'package:material_ui/material_ui.dart';

/// 5.4.1: kho màu theo nhóm trong bảng chọn màu ("Kho màu").
///
/// Khoảng 140 màu chia 6 nhóm để người dùng lướt chọn nhanh; muốn màu khác nữa
/// thì kéo thanh Sắc / Độ đậm / Độ sáng hoặc nhập mã màu ở mục "Tự pha".
class ColorFamily {
  const ColorFamily(this.name, this.colors);
  final String name;
  final List<int> colors;
}

const colorFamilies = <ColorFamily>[
  ColorFamily('Tươi', [
    0xFFE53935, 0xFFD81B60, 0xFF8E24AA, 0xFF5E35B1, 0xFF3949AB, 0xFF1E88E5, //
    0xFF039BE5, 0xFF00ACC1, 0xFF00897B, 0xFF43A047, 0xFF7CB342, 0xFFC0CA33, //
    0xFFFDD835, 0xFFFFB300, 0xFFFB8C00, 0xFFF4511E, 0xFF6D4C41, 0xFF546E7A, //
    0xFFB71C1C, 0xFF880E4F, 0xFF4A148C, 0xFF1A237E, 0xFF0D47A1, 0xFF004D40, //
    0xFF1B5E20, 0xFFE65100, //
  ]),
  ColorFamily('Pastel', [
    0xFFFFCDD2, 0xFFF8BBD0, 0xFFE1BEE7, 0xFFD1C4E9, 0xFFC5CAE9, 0xFFBBDEFB, //
    0xFFB3E5FC, 0xFFB2EBF2, 0xFFB2DFDB, 0xFFC8E6C9, 0xFFDCEDC8, 0xFFF0F4C3, //
    0xFFFFF9C4, 0xFFFFECB3, 0xFFFFE0B2, 0xFFFFCCBC, 0xFFD7CCC8, 0xFFCFD8DC, //
    0xFFFDE2E4, 0xFFE2ECE9, 0xFFFFF1E6, 0xFFE8E0F8, 0xFFDDF3F5, 0xFFF6EAC2, //
  ]),
  ColorFamily('Đất & gỗ', [
    0xFF8D6E63, 0xFF795548, 0xFF5D4037, 0xFF3E2723, 0xFFA1887F, 0xFFBCAAA4, //
    0xFFC19A6B, 0xFFA0522D, 0xFF8B4513, 0xFFCC7722, 0xFFB7410E, 0xFF6B8E23, //
    0xFF556B2F, 0xFF808000, 0xFF9C8B5A, 0xFFD2B48C, 0xFFE2725B, 0xFF9E5E3F, //
    0xFF7B5B3A, 0xFF5E7253, 0xFF8A9A5B, 0xFFB5A642, 0xFF704214, 0xFFD4A373, //
  ]),
  ColorFamily('Trầm', [
    0xFF2C3E50, 0xFF34495E, 0xFF4A3B5C, 0xFF5B3256, 0xFF6B2737, 0xFF7B2D26, //
    0xFF2F4F4F, 0xFF264653, 0xFF2A5C4D, 0xFF3B5249, 0xFF1F3A5F, 0xFF3D405B, //
    0xFF5C4B51, 0xFF6D597A, 0xFF8D5A6B, 0xFF6B705C, 0xFF4F6D7A, 0xFF3F4E4F, //
    0xFF22223B, 0xFF4A4E69, 0xFF9A8C98, 0xFF7D6B91, 0xFF5E6472, 0xFF355070, //
  ]),
  ColorFamily('Neon', [
    0xFFFF1744, 0xFFF50057, 0xFFD500F9, 0xFF651FFF, 0xFF3D5AFE, 0xFF2979FF, //
    0xFF00B0FF, 0xFF00E5FF, 0xFF1DE9B6, 0xFF00E676, 0xFF76FF03, 0xFFC6FF00, //
    0xFFFFEA00, 0xFFFFC400, 0xFFFF9100, 0xFFFF3D00, 0xFFFF4081, 0xFFE040FB, //
    0xFF7C4DFF, 0xFF536DFE, 0xFF448AFF, 0xFF40C4FF, 0xFF18FFFF, 0xFF64FFDA, //
  ]),
  ColorFamily('Xám & đơn sắc', [
    0xFFFFFFFF, 0xFFFAFAFA, 0xFFF5F5F5, 0xFFEEEEEE, 0xFFE0E0E0, 0xFFBDBDBD, //
    0xFF9E9E9E, 0xFF757575, 0xFF616161, 0xFF424242, 0xFF303030, 0xFF212121, //
    0xFF121212, 0xFF000000, 0xFFF5F2EE, 0xFFE8E2DA, 0xFFA39E93, 0xFF5E5A53, //
    0xFFF1F4F8, 0xFFDDE3EA, 0xFF8A97A8, 0xFF4B5563, 0xFF2D333B, 0xFF1C2128, //
  ]),
];

/// Số màu trong kho.
int get colorLibrarySize => colorFamilies.fold(0, (n, f) => n + f.colors.length);

/// Dải đậm nhạt của một màu: 9 bậc từ rất nhạt đến rất đậm, giữ sắc màu.
List<Color> shadesOf(Color c) {
  final h = HSLColor.fromColor(c);
  return [
    for (final l in const [.94, .86, .76, .66, .56, .46, .36, .26, .16])
      Color(h.withLightness(l).toColor().toARGB32()),
  ];
}
