import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/planner_extra.dart';
import 'companion.dart' show MamColors;

/// Một cây trong khu vườn tập trung. Dùng ảnh gốm 3D mềm mịn khi có sẵn
/// (`assets/plants_3d/`) kèm vầng sáng studio và tỷ lệ lớn dần theo [growth];
/// tự dùng hoạ sĩ 2.5D có khối bóng khi chưa có ảnh 3D riêng.
class Plant extends StatelessWidget {
  const Plant({super.key, required this.kind, required this.growth, this.size = 120, this.semanticLabel});
  final String kind;
  final double growth;
  final double size;
  final String? semanticLabel;

  static String? _asset3d(String kind) => switch (kind) {
        'mam' || 'sprout' => 'assets/plants_3d/plant_sprout.webp',
        'hoa' || 'lavender' => 'assets/plants_3d/plant_lavender.webp',
        'dao' || 'peach' => 'assets/plants_3d/plant_peach.webp',
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final g = growth.clamp(0.0, 1.0);
    final info = plantKind(kind);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final asset = _asset3d(kind);
    final vec = CustomPaint(painter: PlantPainter(info, g));
    final auraColor = g >= 0.99 ? Color(info.bloom) : Color(info.leaf);

    final art = SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Vầng sáng studio mềm phía sau chậu cây.
          Container(
            width: size * 0.88,
            height: size * 0.88,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  auraColor.withValues(alpha: dark ? 0.24 : 0.18),
                  auraColor.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          // Bóng tiếp xúc mềm dưới đáy chậu.
          Positioned(
            bottom: size * 0.05,
            child: Container(
              width: size * 0.56,
              height: size * 0.10,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: RadialGradient(
                  colors: [
                    Colors.black.withValues(alpha: dark ? 0.34 : 0.16),
                    Colors.black.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          if (asset != null)
            Transform.scale(
              scale: 0.78 + g * 0.22,
              alignment: Alignment.bottomCenter,
              child: Image.asset(
                asset,
                width: size * 0.92,
                height: size * 0.92,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                filterQuality: FilterQuality.high,
                frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : vec,
                errorBuilder: (_, _, _) => vec,
              ),
            )
          else
            SizedBox.square(dimension: size, child: vec),
        ],
      ),
    );
    return semanticLabel == null ? ExcludeSemantics(child: art) : Semantics(label: semanticLabel, image: true, child: art);
  }
}

class PlantPainter extends CustomPainter {
  PlantPainter(this.kind, this.growth);
  final PlantKind kind;
  final double growth;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    final outline = Paint()
      ..color = MamColors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint();

    // Chậu gốm 2.5D có chuyển sắc ấm & điểm sáng phản chiếu.
    final pot = Path()
      ..moveTo(30, 74)
      ..lineTo(70, 74)
      ..lineTo(65, 94)
      ..quadraticBezierTo(50, 97, 35, 94)
      ..close();
    canvas.drawPath(
      pot,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFE69771), Color(0xFFFBC39E), Color(0xFFE08B63)],
          stops: [0.0, 0.38, 1.0],
        ).createShader(const Rect.fromLTWH(30, 74, 40, 23)),
    );
    final rim = RRect.fromRectAndRadius(const Rect.fromLTWH(27, 67, 46, 10), const Radius.circular(5));
    canvas.drawRRect(
      rim,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFD6B8), Color(0xFFEA9A72)],
        ).createShader(const Rect.fromLTWH(27, 67, 46, 10)),
    );
    canvas.drawPath(pot, outline..strokeWidth = 1.6);
    canvas.drawRRect(rim, outline..strokeWidth = 1.6);
    // Phản sáng gốm nhỏ.
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(35, 78, 4.5, 11), const Radius.circular(3)),
      Paint()..color = Colors.white.withValues(alpha: 0.32),
    );
    // Đất mịn.
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 69), width: 39, height: 5.5), fill..color = const Color(0xFF6B4F42));

    final leaf = Color(kind.leaf);
    final bloom = Color(kind.bloom);
    final g = growth;
    if (g <= 0) {
      // Hạt giống nằm trên đất.
      canvas.drawOval(Rect.fromCenter(center: const Offset(50, 66), width: 9, height: 6), fill..color = const Color(0xFFB98B6E));
      canvas.drawOval(Rect.fromCenter(center: const Offset(50, 66), width: 9, height: 6), outline..strokeWidth = 1.8);
      canvas.restore();
      return;
    }
    // Thân cao dần theo [g].
    final double height = 10 + 46 * math.min(1.0, g / 0.8);
    final top = Offset(50, 68 - height);
    final stem = Path()
      ..moveTo(50, 68)
      ..quadraticBezierTo(47, 68 - height * .5, top.dx, top.dy);
    canvas.drawPath(stem, Paint()
      ..color = MamColors.leafDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round);

    // Lá: số cặp lá tăng theo giai đoạn.
    final pairs = g < .2 ? 1 : (g < .6 ? 2 : 3);
    for (var i = 0; i < pairs; i++) {
      final t = (i + 1) / (pairs + 1);
      final y = 68 - height * (1 - t * .9);
      final sz = 9 + 6 * (1 - t) + (g < .2 ? 0 : 3);
      _leaf(canvas, Offset(49, y), -0.7, sz, leaf, outline);
      _leaf(canvas, Offset(51, y - 3), 0.7, sz, leaf, outline, mirror: true);
    }
    // Ngọn: búp → hoa.
    if (g >= 1) {
      for (var i = 0; i < 5; i++) {
        final a = i * 2 * math.pi / 5 - math.pi / 2;
        final c = top + Offset(math.cos(a), math.sin(a)) * 6.5;
        canvas.drawCircle(c, 5.5, fill..color = bloom);
        canvas.drawCircle(c, 5.5, outline..strokeWidth = 1.8);
      }
      canvas.drawCircle(top, 4, fill..color = const Color(0xFFFFD66B));
      canvas.drawCircle(top, 4, outline);
    } else if (g >= .6) {
      final bud = Rect.fromCenter(center: top.translate(0, -2), width: 9, height: 12);
      canvas.drawOval(bud, fill..color = bloom.withValues(alpha: .85));
      canvas.drawOval(bud, outline..strokeWidth = 1.8);
    } else {
      _leaf(canvas, top, 0, 7, leaf, outline..strokeWidth = 1.8);
    }
    canvas.restore();
  }

  void _leaf(Canvas canvas, Offset base, double angle, double len, Color color, Paint outline, {bool mirror = false}) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    canvas.scale(mirror ? -1 : 1, 1);
    final p = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-len * .5, -len * .8, -len * 1.2, -len * .2)
      ..quadraticBezierTo(-len * .5, len * .35, 0, 0)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
    canvas.drawPath(p, outline..strokeWidth = 1.8);
    canvas.restore();
  }

  @override
  bool shouldRepaint(PlantPainter old) => old.growth != growth || old.kind.id != kind.id;
}
