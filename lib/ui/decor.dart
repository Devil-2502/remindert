import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 5.1+: nền đầu trang chuyển sắc nhẹ theo buổi trong ngày (Sáng / Trưa /
/// Hoàng hôn / Đêm sao), phủ hoạ tiết lá tre rất mờ. Vẽ tĩnh trong
/// RepaintBoundary nên không ảnh hưởng tốc độ cuộn.
class LeafBackdrop extends StatelessWidget {
  const LeafBackdrop({super.key, this.height = 280, this.hour});
  final double height;
  final int? hour;

  @override
  Widget build(BuildContext context) {
    final b = context.brand;
    final c = context.colors;
    final dark = context.isDark;
    final h = hour ?? 10;
    final isMorning = h >= 5 && h < 11;
    final isSunset = h >= 16 && h < 20;
    final isNight = h >= 20 || h < 5;

    final topColor = isSunset
        ? Color.lerp(b.headerTop, dark ? const Color(0xFF3E2924) : const Color(0xFFFFE4D2), dark ? .28 : .42)!
        : isNight
            ? Color.lerp(b.headerTop, dark ? const Color(0xFF1D2245) : const Color(0xFFE3E0FA), dark ? .45 : .45)!
            : isMorning
                ? Color.lerp(b.headerTop, dark ? const Color(0xFF1D332B) : const Color(0xFFE9FBF3), dark ? .22 : .35)!
                : b.headerTop;
    final glowRight = isSunset
        ? const Color(0xFFFFB07C)
        : isNight
            ? const Color(0xFF8C7EFF)
            : isMorning
                ? const Color(0xFFFFE18C)
                : b.mint;
    final glowLeft = isSunset
        ? const Color(0xFFF794B6)
        : isNight
            ? const Color(0xFF5677D9)
            : isMorning
                ? b.mint
                : b.accent;

    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [topColor, c.surface],
                    ),
                  ),
                ),
                // Vầng sáng aurora pastel chuyển sắc theo buổi.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0.85, -0.75),
                      radius: 0.95,
                      colors: [
                        glowRight.withValues(alpha: dark ? .16 : .22),
                        glowRight.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.85, -0.6),
                      radius: 0.9,
                      colors: [
                        glowLeft.withValues(alpha: dark ? .12 : .15),
                        glowLeft.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
                CustomPaint(painter: LeafPatternPainter(b.leaf, stars: isNight, dark: dark)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LeafPatternPainter extends CustomPainter {
  LeafPatternPainter(this.color, {this.stars = false, this.dark = false});
  final Color color;
  final bool stars;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final r = math.Random(3);
    for (var i = 0; i < 9; i++) {
      final x = size.width * (.45 + r.nextDouble() * .6);
      final y = size.height * r.nextDouble() * .75;
      final len = 40 + r.nextDouble() * 50;
      final ang = -.9 + r.nextDouble() * 1.4;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(ang);
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(len * .5, -len * .16, len, 0)
          ..quadraticBezierTo(len * .5, len * .16, 0, 0),
        p,
      );
      canvas.restore();
    }
    if (stars) {
      final sp = Paint()..color = (dark ? const Color(0xFFFFF4C2) : const Color(0xFF7B6EF6)).withValues(alpha: dark ? .35 : .22);
      for (final (sx, sy, sr) in const [
        (.12, .12, 1.8),
        (.26, .08, 1.3),
        (.42, .16, 1.6),
        (.64, .10, 2.0),
        (.78, .18, 1.4),
        (.88, .09, 1.8),
        (.52, .26, 1.2),
      ]) {
        canvas.drawCircle(Offset(size.width * sx, size.height * sy), sr, sp);
      }
    }
  }

  @override
  bool shouldRepaint(LeafPatternPainter old) => old.color != color || old.stars != stars || old.dark != dark;
}

/// Kính mờ dùng vừa phải (thanh tab, tấm trượt, thanh nhập nhanh).
/// Khi tắt kính mờ / tắt hiệu ứng: nền đặc gần giống, không làm mờ (nhẹ máy).
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = Radii.xl, this.padding, this.opacity = .78});
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final on = context.glassOn;
    final shape = BorderRadius.circular(radius);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: on ? c.surfaceContainerLow.withValues(alpha: dark ? opacity - .06 : opacity) : c.surfaceContainerLow,
        borderRadius: shape,
        border: Border.all(color: dark ? Colors.white.withValues(alpha: .07) : Colors.white.withValues(alpha: .6)),
        boxShadow: [
          BoxShadow(color: c.primary.withValues(alpha: dark ? .0 : .10), blurRadius: 24, offset: const Offset(0, 8)),
        ],
      ),
      child: child,
    );
    if (!on) return box;
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: box),
    );
  }
}
