import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// 5.5: màu widget màn hình chính lấy từ bảng màu của app (khi bật "Widget
/// dùng màu của app"). Vai trò khớp WidgetThemeMap.kt / widget_colors.xml.
Map<String, String> widgetColorSet(AppPalette p, {required bool dark}) {
  final bg = p.backgroundFor(dark);
  final row = p.cardFor(dark) ?? (dark ? Color.lerp(bg, Colors.white, .07)! : Color.lerp(bg, Colors.white, .7)!);
  final text = _contrast(bg, const Color(0xFF1F1B2E)) > _contrast(bg, const Color(0xFFF2EFF7)) ? const Color(0xFF1F1B2E) : const Color(0xFFF2EFF7);
  final accent = p.primaryFor(dark);
  final onAccent = _contrast(accent, const Color(0xFF1F1B2E)) > _contrast(accent, Colors.white) ? const Color(0xFF1F1B2E) : Colors.white;
  final tile = Color.lerp(bg, accent, dark ? .28 : .16)!;
  final onTile = dark ? Color.lerp(accent, Colors.white, .55)! : Color.lerp(accent, Colors.black, .45)!;
  return {
    'bg': hexOf(bg),
    'row': hexOf(row),
    'text': hexOf(text),
    'subtle': hexOf(Color.lerp(text, bg, .38)!),
    'accent': hexOf(accent),
    'onAccent': hexOf(onAccent),
    'tile': hexOf(tile),
    'onTile': hexOf(onTile),
  };
}

Map<String, Object> widgetTheme(AppPalette p) => {
      'id': p.id,
      'light': widgetColorSet(p, dark: false),
      'dark': widgetColorSet(p, dark: true),
    };

String hexOf(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return la > lb ? (la + .05) / (lb + .05) : (lb + .05) / (la + .05);
}
