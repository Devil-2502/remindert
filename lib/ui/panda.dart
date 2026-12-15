import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/companion_models.dart';
import 'cat.dart' show CatMood, paintItemArt;
import 'companion.dart' show MamColors;

/// Màu tre: mint dịu (cùng họ với lá của Bạn Mầm).
abstract final class BambooColors {
  static const stalk = Color(0xFF8FDCB9);
  static const stalkShade = Color(0xFF5FC29C);
  static const node = Color(0xFF3FAE8A);
  static const leaf = Color(0xFF6FD3B0);
  static const leafDark = Color(0xFF3FAE8A);
}

/// Vẽ một cây tre [segments] đốt (2–3), [leaves] lá (2–3), từ gốc [base] lên
/// theo góc [tilt] (radian, 0 = thẳng đứng), cao [h], dày [w].
void paintBamboo(Canvas canvas, Offset base, double h, double w,
    {int segments = 3, int leaves = 3, double tilt = 0, double leafSway = 0, double stroke = 2.4, Color outline = MamColors.outline}) {
  final line = Paint()
    ..color = outline
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas.save();
  canvas.translate(base.dx, base.dy);
  canvas.rotate(tilt);
  final seg = h / segments;
  for (var i = 0; i < segments; i++) {
    final top = -seg * (i + 1);
    final rect = Rect.fromLTWH(-w / 2, top, w, seg);
    final r = RRect.fromRectAndRadius(rect, Radius.circular(w * .42));
    canvas.drawRRect(
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFBDF5DB), BambooColors.stalk, BambooColors.stalkShade],
          stops: [0.0, 0.45, 1.0],
        ).createShader(rect),
    );
    canvas.save();
    canvas.clipRRect(r);
    canvas.drawRect(Rect.fromLTWH(-w * .32, top + 1, w * .18, seg - 2), Paint()..color = Colors.white.withValues(alpha: .35));
    canvas.restore();
    canvas.drawRRect(r, line);
    // Mắt tre.
    if (i > 0) {
      canvas.drawLine(Offset(-w * .62, -seg * i), Offset(w * .62, -seg * i), line..strokeWidth = stroke * 1.1);
      line.strokeWidth = stroke;
    }
  }
  // Lá ở đốt trên cùng, toả sang hai bên.
  const angles = [-1.05, 0.95, -0.25];
  for (var i = 0; i < leaves.clamp(0, 3); i++) {
    final at = Offset(0, -h + seg * (i == 2 ? .05 : .35));
    final a = angles[i] + leafSway * (i.isEven ? 1 : -1);
    final len = math.min(seg * (i == 2 ? .9 : 1.15), w * (i == 2 ? 2.6 : 3.2));
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(a);
    final leaf = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-len * .28, -len * .5, 0, -len)
      ..quadraticBezierTo(len * .28, -len * .5, 0, 0)
      ..close();
    canvas.drawPath(
      leaf,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: i == 1
              ? const [BambooColors.leaf, BambooColors.leafDark]
              : const [Color(0xFFA2F2D4), BambooColors.leaf],
        ).createShader(Rect.fromLTWH(-len * .3, -len, len * .6, len)),
    );
    canvas.drawLine(
      Offset(0, -len * .12),
      Offset(0, -len * .76),
      Paint()
        ..color = BambooColors.node.withValues(alpha: .65)
        ..strokeWidth = stroke * .45
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(leaf, line);
    canvas.restore();
  }
  canvas.restore();
}

/// Vẽ bé gấu trúc trên lưới 100 × 100, cùng nét viền và bảng màu với bé mèo
/// và Bạn Mầm. [t] (0…1) là pha chuyển động; null = hình tĩnh.
///
/// Dáng chibi: đầu tròn lớn, mắt to trong quầng mắt hình giọt nước, má hồng
/// đào, tay ôm một cây tre 3 đốt màu mint. Bảy biểu cảm dùng chung [CatMood].
class PandaPainter extends CustomPainter {
  PandaPainter(this.pet, this.mood, {this.t, this.showToy = false, this.view = PandaView.front});
  final Pet pet;
  final CatMood mood;
  final double? t;
  final bool showToy;
  final PandaView view;

  static const _outline = MamColors.outline;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    final coat = coatById(pet.coat);
    final white = Color(coat.base);
    final shade = Color(coat.shade);
    final dark = Color(coat.patch ?? 0xFF3E3A55);
    final stage = pet.stage.clamp(0, 2);
    final grow = const [0.82, 0.92, 1.0][stage];
    const ground = 90.0;
    canvas.translate(50, ground);
    canvas.scale(grow);
    canvas.translate(-50, -ground);
    final phase = (t ?? 0) * 2 * math.pi;
    final breathe = t == null ? 0.0 : math.sin(phase) * 0.7;
    final sway = t == null ? 0.0 : math.sin(phase) * 0.06;
    final blink = t != null && (t! % 0.5) > 0.47;
    final turn = view == PandaView.threeQuarter ? 2.0 : 0.0; // Nghiêng 3/4 sang phải.

    final headR = const [22.0, 20.5, 19.5][stage];
    final hugging = mood == CatMood.idle || mood == CatMood.happy;
    final bodyW = const [32.0, 38.0, 44.0][stage];
    final bodyH = const [24.0, 29.0, 33.0][stage] + breathe;
    final bodyTop = ground - bodyH;
    var head = Offset(50 + turn * 3, bodyTop - headR * 0.42);
    if (mood == CatMood.sleep) head = head.translate(-2, 3);
    if (mood == CatMood.eat) head = head.translate(0, 1.5);

    final stroke = Paint()
      ..color = _outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..style = PaintingStyle.fill;

    // Bóng đổ mềm.
    final shadowRect = Rect.fromCenter(center: const Offset(50, ground + 2), width: bodyW + 28, height: 8);
    canvas.drawOval(
      shadowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [_outline.withValues(alpha: .16), _outline.withValues(alpha: 0)],
        ).createShader(shadowRect),
    );

    // Tre dựa bên cạnh (khi không ôm).
    if (!hugging && mood != CatMood.eat) {
      paintBamboo(canvas, Offset(50 - bodyW / 2 - 7, ground), 46 + stage * 4, 6.2,
          tilt: -0.12, leafSway: sway, segments: 3, leaves: 2);
    }

    // Chân (đen), ngồi xoè.
    for (final side in [-1.0, 1.0]) {
      final foot = Rect.fromCenter(center: Offset(50 + side * bodyW * .3, ground - 3.5), width: bodyW * .36, height: 9);
      canvas.drawOval(foot, fill..color = dark);
      canvas.drawOval(foot, stroke);
      // Đệm chân màu đào.
      canvas.drawCircle(foot.center.translate(side * 1, .5), 1.9, fill..color = MamColors.cheek.withValues(alpha: .9));
    }

    // Thân trắng tròn đổ khối mềm.
    final body = Path()
      ..moveTo(50 - bodyW / 2, ground - 4)
      ..cubicTo(50 - bodyW / 2 - 3, ground - bodyH * .6, 50 - bodyW * .3, bodyTop, 50, bodyTop)
      ..cubicTo(50 + bodyW * .3, bodyTop, 50 + bodyW / 2 + 3, ground - bodyH * .6, 50 + bodyW / 2, ground - 4)
      ..quadraticBezierTo(50, ground + 1, 50 - bodyW / 2, ground - 4)
      ..close();
    final bodyRect = Rect.fromLTRB(50 - bodyW / 2 - 3, bodyTop, 50 + bodyW / 2 + 3, ground + 1);
    canvas.drawPath(
      body,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.45),
          radius: 1.05,
          colors: [Color.lerp(white, Colors.white, .45)!, white, shade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(bodyRect),
    );
    canvas.save();
    canvas.clipPath(body);
    canvas.drawOval(Rect.fromCenter(center: Offset(50, ground), width: bodyW * 1.2, height: bodyH * .42), fill..color = shade.withValues(alpha: .65));
    canvas.restore();
    canvas.drawPath(body, stroke);

    // Phụ kiện ở cổ.
    _neckAccessory(canvas, head, headR, stroke);

    // Tai tròn sẫm có ánh sáng nhẹ và lòng tai hồng đào.
    for (final side in [-1.0, 1.0]) {
      final a = -math.pi / 2 + side * 0.78 + (mood == CatMood.sleep ? side * .1 : 0);
      final c = head + Offset(math.cos(a), math.sin(a)) * (headR * .98);
      final r = headR * (side > 0 && turn > 0 ? .36 : .4);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.4),
            colors: [Color.lerp(dark, Colors.white, .16)!, dark],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
      canvas.drawCircle(c, r * .48, fill..color = Color.lerp(dark, MamColors.cheek, .55)!);
      canvas.drawCircle(c, r, stroke);
    }

    // Đầu trắng, hơi bè ngang, đổ khối mềm + ánh sáng trên trán.
    final headRect = Rect.fromCenter(center: head, width: headR * 2.3, height: headR * 1.95);
    canvas.drawOval(
      headRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.48),
          radius: 1.08,
          colors: [Color.lerp(white, Colors.white, .5)!, white, shade],
          stops: const [0.0, 0.65, 1.0],
        ).createShader(headRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(headRect));
    canvas.drawOval(Rect.fromCenter(center: head.translate(0, headR * .95), width: headR * 2.5, height: headR * .7),
        fill..color = shade.withValues(alpha: .6));
    canvas.save();
    canvas.translate(head.dx - headR * .38, head.dy - headR * .58);
    canvas.rotate(-0.4);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: headR * .55, height: headR * .24),
        Paint()..color = Colors.white.withValues(alpha: .65));
    canvas.restore();
    canvas.restore();
    canvas.drawOval(headRect, stroke);

    // Quầng mắt hình giọt nước, đuôi chĩa xuống ra ngoài.
    final eyeY = headR * .02;
    final eyeDx = headR * .45;
    for (final side in [-1.0, 1.0]) {
      final c = head.translate(side * eyeDx + turn * 2.5, eyeY);
      final r = headR * (side > 0 && turn > 0 ? .25 : .28);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(-side * 0.62);
      final drop = Path()
        ..moveTo(0, r * 1.75)
        ..cubicTo(-r * 1.35, r * .55, -r * 1.15, -r * 1.25, 0, -r * 1.1)
        ..cubicTo(r * 1.15, -r * 1.25, r * 1.35, r * .55, 0, r * 1.75)
        ..close();
      canvas.drawPath(drop, fill..color = dark);
      canvas.restore();
    }

    // Mắt to.
    final eyeR = const [3.9, 3.6, 3.4][stage];
    for (final side in [-1.0, 1.0]) {
      final c = head.translate(side * eyeDx + turn * 2.5, eyeY);
      switch (mood) {
        case CatMood.happy || CatMood.celebrate || CatMood.eat:
          _arc(canvas, c, Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2
            ..strokeCap = StrokeCap.round, up: true);
        case CatMood.sleep:
          _arc(canvas, c.translate(0, 1), Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round, up: false);
        default:
          if (blink) {
            canvas.drawLine(c.translate(-3, 0), c.translate(3, 0), Paint()
              ..color = Colors.white
              ..strokeWidth = 2
              ..strokeCap = StrokeCap.round);
          } else {
            final look = mood == CatMood.focus ? const Offset(0, 1.6) : Offset(turn * 1.2, 0);
            canvas.drawCircle(c, eyeR * 1.24, fill..color = Colors.white);
            canvas.drawCircle(c + look, eyeR, fill..color = _outline);
            canvas.drawArc(
              Rect.fromCircle(center: c + look, radius: eyeR * .72),
              0.35,
              math.pi - 0.7,
              false,
              Paint()
                ..color = const Color(0xFFA48EFF).withValues(alpha: .7)
                ..style = PaintingStyle.stroke
                ..strokeWidth = eyeR * .28
                ..strokeCap = StrokeCap.round,
            );
            canvas.drawCircle(c + look + const Offset(-1.1, -1.2), eyeR * .42, fill..color = Colors.white);
            canvas.drawCircle(c + look + const Offset(1.1, 1.1), eyeR * .2, fill..color = Colors.white.withValues(alpha: .9));
          }
      }
    }

    // Má hồng đào tán mềm.
    for (final cx in [head.dx - headR * .72 + turn * 2, head.dx + headR * .72 + turn * 1.5]) {
      final r = Rect.fromCenter(center: Offset(cx, head.dy + headR * .42), width: 10.5, height: 6.5);
      canvas.drawOval(
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [MamColors.cheek.withValues(alpha: .88), MamColors.cheek.withValues(alpha: 0)],
          ).createShader(r),
      );
    }

    // Mũi bóng và miệng.
    final nose = head.translate(turn * 3, headR * .34);
    canvas.drawOval(Rect.fromCenter(center: nose, width: 5.2, height: 3.4), Paint()..color = _outline);
    canvas.drawCircle(nose.translate(-1.0, -0.7), 0.75, Paint()..color = Colors.white.withValues(alpha: .75));
    final m = Paint()
      ..color = _outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    if (mood == CatMood.celebrate || mood == CatMood.happy) {
      final mouth = Path()
        ..moveTo(nose.dx - 3.6, nose.dy + 2.6)
        ..quadraticBezierTo(nose.dx, nose.dy + 8.5, nose.dx + 3.6, nose.dy + 2.6)
        ..close();
      canvas.drawPath(mouth, Paint()..color = const Color(0xFFE38C9E));
      canvas.drawPath(mouth, m);
    } else if (mood == CatMood.sleep) {
      canvas.drawCircle(nose.translate(0, 4), 1.4, m);
    } else if (mood == CatMood.eat) {
      canvas.drawOval(Rect.fromCenter(center: nose.translate(0, 4.2), width: 4.4, height: 3.2), Paint()..color = const Color(0xFFB4475F));
    } else {
      canvas.drawArc(Rect.fromCenter(center: nose.translate(-2, 2.8), width: 4, height: 3.6), 0, math.pi, false, m);
      canvas.drawArc(Rect.fromCenter(center: nose.translate(2, 2.8), width: 4, height: 3.6), 0, math.pi, false, m);
    }

    // Phụ kiện trên đầu.
    _headAccessory(canvas, head, headR, stroke);

    // Tay ngắn tròn (dưới cằm) và đạo cụ theo biểu cảm.
    final armY = math.max(head.dy + headR * .9, bodyTop + 4);
    final lS = Offset(50 - bodyW * .36, armY);
    final rS = Offset(50 + bodyW * .36, armY);
    switch (mood) {
      case CatMood.idle || CatMood.happy:
        // Ôm cây tre: thân tre đứng trước bụng, ngọn vươn lên cạnh má phải.
        final top = Offset(head.dx + headR * 1.2 + 3, head.dy - headR * .55);
        final base = Offset(50 + bodyW * .28, ground - 1);
        final tilt = math.atan2(top.dx - base.dx, base.dy - top.dy);
        double bambooX(double y) => base.dx + (base.dy - y) * math.tan(tilt);
        paintBamboo(canvas, base, (base - top).distance, 6.4, tilt: tilt, leafSway: sway, segments: 3, leaves: 3);
        final y1 = armY + 7, y2 = armY + 11;
        _arm(canvas, lS, Offset(bambooX(y1) - 4, y1), dark, stroke);
        _arm(canvas, rS, Offset(bambooX(y2) + 3.5, y2), dark, stroke);
      case CatMood.focus:
        _book(canvas, Offset(50, armY + 6), stroke);
        _arm(canvas, lS, Offset(41, armY + 11), dark, stroke);
        _arm(canvas, rS, Offset(59, armY + 11), dark, stroke);
      case CatMood.sleep:
        _arm(canvas, lS, Offset(46, armY + 9), dark, stroke);
        _arm(canvas, rS, Offset(54, armY + 9), dark, stroke);
        _zz(canvas, head.translate(headR + 6, -headR - 2));
      case CatMood.eat:
        // Hai tay cầm đoạn tre non đưa lên miệng (không che mặt).
        final at = Offset(head.dx + 7, armY + 6);
        paintBamboo(canvas, at.translate(0, 9), 26, 5, tilt: .32, segments: 2, leaves: 2, leafSway: sway);
        _arm(canvas, lS, at.translate(-4, 1), dark, stroke);
        _arm(canvas, rS, at.translate(4, 5), dark, stroke);
      case CatMood.play:
        _arm(canvas, lS, Offset(43, armY + 10), dark, stroke);
        _arm(canvas, rS, Offset(50 + bodyW * .62, armY - 4), dark, stroke);
      case CatMood.celebrate:
        _arm(canvas, lS, Offset(50 - bodyW * .6, armY - 11), dark, stroke);
        _arm(canvas, rS, Offset(50 + bodyW * .6, armY - 11), dark, stroke);
        _sparkle(canvas, const Offset(14, 30), 4.5);
        _sparkle(canvas, const Offset(88, 26), 4);
        _sparkle(canvas, const Offset(80, 9), 2.4);
    }
    if (mood == CatMood.happy) _heart(canvas, head.translate(-headR - 6, -headR - 3), 4.5);

    if (mood == CatMood.play || showToy) {
      final toy = itemById(pet.toy) ?? itemById('toy_ball')!;
      final bounce = t == null ? 0.0 : math.sin(phase * 2).abs() * 4;
      final at = mood == CatMood.play ? Offset(50 + bodyW / 2 + 12, ground - 8 - bounce) : Offset(50 + bodyW / 2 + 10, ground - 6);
      paintItemArt(canvas, toy, at, 13);
    }
    canvas.restore();
  }

  void _arm(Canvas canvas, Offset from, Offset to, Color dark, Paint stroke) {
    final p = Paint()
      ..color = _outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(from, to, p);
    canvas.drawLine(from, to, p
      ..color = dark
      ..strokeWidth = 6.6);
  }

  void _neckAccessory(Canvas canvas, Offset head, double headR, Paint stroke) {
    if (pet.accessory != 'acc_panda_scarf') return;
    final neck = head.translate(0, headR * .95);
    final band = RRect.fromRectAndRadius(Rect.fromCenter(center: neck, width: headR * 1.9, height: 6.5), const Radius.circular(3.2));
    final c = Paint()..color = const Color(0xFFFFB48A);
    final tail = Path()
      ..moveTo(neck.dx - 6, neck.dy)
      ..lineTo(neck.dx - 11, neck.dy + 11)
      ..lineTo(neck.dx - 5, neck.dy + 12)
      ..lineTo(neck.dx - 2, neck.dy + 2)
      ..close();
    canvas.drawPath(tail, Paint()..color = const Color(0xFFF7A7BC));
    canvas.drawPath(tail, stroke..strokeWidth = 1.8);
    canvas.drawRRect(band, c);
    canvas.drawRRect(band, stroke);
    // Sọc nhỏ.
    canvas.drawLine(neck.translate(-4, -2), neck.translate(-4, 2), stroke..strokeWidth = 1.2);
    canvas.drawLine(neck.translate(4, -2), neck.translate(4, 2), stroke);
    stroke.strokeWidth = 2.4;
  }

  void _headAccessory(Canvas canvas, Offset head, double headR, Paint stroke) {
    switch (pet.accessory) {
      case 'acc_nonla':
        // Nón lá mini nghiêng nhẹ.
        canvas.save();
        canvas.translate(head.dx, head.dy - headR * .72);
        canvas.rotate(-.12);
        final hat = Path()
          ..moveTo(-headR * 1.05, 2)
          ..lineTo(0, -headR * .95)
          ..lineTo(headR * 1.05, 2)
          ..quadraticBezierTo(0, 5.5, -headR * 1.05, 2)
          ..close();
        canvas.drawPath(hat, Paint()..color = const Color(0xFFF3D9A4));
        canvas.save();
        canvas.clipPath(hat);
        final rib = Paint()
          ..color = const Color(0xFFD9B56E)
          ..strokeWidth = 1.2;
        for (var i = 1; i < 4; i++) {
          final y = -headR * .95 + i * headR * .26;
          canvas.drawLine(Offset(-headR, y), Offset(headR, y), rib);
        }
        canvas.restore();
        canvas.drawPath(hat, stroke..strokeWidth = 2);
        canvas.restore();
      case 'acc_leaf_bow':
        final c = head.translate(headR * .55, -headR * .82);
        for (final side in [-1.0, 1.0]) {
          canvas.save();
          canvas.translate(c.dx, c.dy);
          canvas.rotate(side * 1.2);
          final leaf = Path()
            ..moveTo(0, 0)
            ..quadraticBezierTo(-3.2, -4.5, 0, -9)
            ..quadraticBezierTo(3.2, -4.5, 0, 0)
            ..close();
          canvas.drawPath(leaf, Paint()..color = side < 0 ? BambooColors.leaf : BambooColors.leafDark);
          canvas.drawPath(leaf, stroke..strokeWidth = 1.6);
          canvas.restore();
        }
        canvas.drawCircle(c, 2.2, Paint()..color = const Color(0xFFFFB48A));
        canvas.drawCircle(c, 2.2, stroke);
    }
    stroke.strokeWidth = 2.4;
  }

  void _arc(Canvas canvas, Offset c, Paint p, {required bool up}) {
    final r = Rect.fromCenter(center: c, width: 7.5, height: 6.5);
    canvas.drawArc(r, up ? math.pi + 0.35 : 0.35, math.pi - 0.7, false, p);
  }

  void _book(Canvas canvas, Offset c, Paint stroke) {
    for (final side in [-1.0, 1.0]) {
      final page = Path()
        ..moveTo(c.dx, c.dy + 2)
        ..quadraticBezierTo(c.dx + side * 7, c.dy - 2, c.dx + side * 14, c.dy)
        ..lineTo(c.dx + side * 13, c.dy + 10)
        ..quadraticBezierTo(c.dx + side * 7, c.dy + 8, c.dx, c.dy + 11)
        ..close();
      canvas.drawPath(page, Paint()..color = Colors.white);
      canvas.drawPath(page, stroke..strokeWidth = 1.8);
      final line = Paint()
        ..color = BambooColors.leaf
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 2; i++) {
        canvas.drawLine(Offset(c.dx + side * 3, c.dy + 4 + i * 2.6), Offset(c.dx + side * 10, c.dy + 3.5 + i * 2.6), line);
      }
    }
    stroke.strokeWidth = 2.4;
  }

  void _zz(Canvas canvas, Offset c) {
    final z = Paint()
      ..color = MamColors.sparkle
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final (dx, dy, r) in [(0.0, 0.0, 3.6), (8.0, -8.0, 2.6)]) {
      final x = c.dx + dx, y = c.dy + dy;
      canvas.drawPath(
          Path()
            ..moveTo(x - r, y - r)
            ..lineTo(x + r, y - r)
            ..lineTo(x - r, y + r)
            ..lineTo(x + r, y + r),
          z);
    }
  }

  void _heart(Canvas canvas, Offset c, double r) {
    final p = Path()
      ..moveTo(c.dx, c.dy + r)
      ..cubicTo(c.dx - r * 2, c.dy - r * .2, c.dx - r * .9, c.dy - r * 1.6, c.dx, c.dy - r * .5)
      ..cubicTo(c.dx + r * .9, c.dy - r * 1.6, c.dx + r * 2, c.dy - r * .2, c.dx, c.dy + r)
      ..close();
    canvas.drawPath(p, Paint()..color = const Color(0xFFF7A7BC));
    canvas.drawPath(p, Paint()
      ..color = _outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6);
  }

  void _sparkle(Canvas canvas, Offset c, double r) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r * 2)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r * 2, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r * 2)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r * 2, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r * 2)
      ..close();
    canvas.drawPath(p, Paint()..color = MamColors.sparkle);
  }

  @override
  bool shouldRepaint(PandaPainter old) =>
      old.t != t ||
      old.mood != mood ||
      old.showToy != showToy ||
      old.view != view ||
      old.pet.coat != pet.coat ||
      old.pet.stage != pet.stage ||
      old.pet.accessory != pet.accessory ||
      old.pet.toy != pet.toy;
}

enum PandaView { front, threeQuarter }

/// Hình vật phẩm mới của bản 5.0 (gọi từ [paintItemArt]). Trả về false nếu
/// không phải vật phẩm của bản này.
bool paintV5ItemArt(Canvas canvas, ShopItem item, Offset c, double r, Paint stroke) {
  final c1 = Paint()..color = Color(item.color);
  final c2 = Paint()..color = Color(item.color2);
  switch (item.id) {
    case 'acc_nonla':
      final hat = Path()
        ..moveTo(c.dx - r * 1.05, c.dy + r * .35)
        ..lineTo(c.dx, c.dy - r * .75)
        ..lineTo(c.dx + r * 1.05, c.dy + r * .35)
        ..quadraticBezierTo(c.dx, c.dy + r * .6, c.dx - r * 1.05, c.dy + r * .35)
        ..close();
      canvas.drawPath(hat, c1);
      canvas.save();
      canvas.clipPath(hat);
      for (var i = 1; i < 4; i++) {
        canvas.drawLine(Offset(c.dx - r, c.dy - r * .75 + i * r * .3), Offset(c.dx + r, c.dy - r * .75 + i * r * .3),
            Paint()
              ..color = Color(item.color2)
              ..strokeWidth = r * .07);
      }
      canvas.restore();
      canvas.drawPath(hat, stroke);
      return true;
    case 'acc_panda_scarf':
      final band = RRect.fromRectAndRadius(Rect.fromCenter(center: c.translate(0, -r * .3), width: r * 1.8, height: r * .55), Radius.circular(r * .27));
      final tail = Path()
        ..moveTo(c.dx - r * .2, c.dy - r * .2)
        ..lineTo(c.dx - r * .75, c.dy + r * .9)
        ..lineTo(c.dx - r * .1, c.dy + r * .95)
        ..lineTo(c.dx + r * .15, c.dy - r * .1)
        ..close();
      canvas.drawPath(tail, c2);
      canvas.drawPath(tail, stroke);
      canvas.drawRRect(band, c1);
      canvas.drawRRect(band, stroke);
      return true;
    case 'acc_leaf_bow':
      for (final side in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(side * 1.25);
        final leaf = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-r * .4, -r * .5, 0, -r * 1.0)
          ..quadraticBezierTo(r * .4, -r * .5, 0, 0)
          ..close();
        canvas.drawPath(leaf, side < 0 ? c1 : c2);
        canvas.drawPath(leaf, stroke);
        canvas.restore();
      }
      canvas.drawCircle(c, r * .22, Paint()..color = const Color(0xFFFFB48A));
      canvas.drawCircle(c, r * .22, stroke);
      return true;
    case 'toy_ball':
      canvas.drawCircle(c, r * .75, c1);
      final weave = Paint()
        ..color = Color(item.color2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .12
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(c.translate(-r * .65, -r * .2), c.translate(r * .65, r * .2), weave);
      canvas.drawLine(c.translate(-r * .2, -r * .65), c.translate(r * .2, r * .65), weave);
      canvas.drawLine(c.translate(-r * .55, r * .4), c.translate(r * .4, -r * .55), weave);
      canvas.drawCircle(c, r * .75, stroke);
      return true;
    case 'toy_swing':
      canvas.drawLine(c.translate(-r * .9, -r * .9), c.translate(r * .9, -r * .9), stroke..strokeWidth = r * .14);
      for (final dx in [-.55, .55]) {
        canvas.drawLine(c.translate(dx * r, -r * .9), c.translate(dx * r, r * .35), Paint()
          ..color = Color(item.color2)
          ..strokeWidth = r * .1);
      }
      final seat = RRect.fromRectAndRadius(Rect.fromCenter(center: c.translate(0, r * .45), width: r * 1.5, height: r * .35), Radius.circular(r * .15));
      canvas.drawRRect(seat, c1);
      canvas.drawRRect(seat, stroke);
      return true;
    case 'toy_pinwheel':
      canvas.drawLine(c, c.translate(0, r * 1.0), stroke..strokeWidth = r * .12);
      for (var i = 0; i < 4; i++) {
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(i * math.pi / 2);
        final blade = Path()
          ..moveTo(0, 0)
          ..lineTo(r * .75, -r * .1)
          ..lineTo(r * .55, -r * .65)
          ..close();
        canvas.drawPath(blade, i.isEven ? c1 : c2);
        canvas.drawPath(blade, stroke..strokeWidth = r * .08);
        canvas.restore();
      }
      canvas.drawCircle(c, r * .12, Paint()..color = MamColors.outline);
      return true;
    default:
      return false;
  }
}

/// Chậu tre (bản 5.0). Trả về false nếu không phải chậu tre.
bool paintBambooPot(Canvas canvas, ShopItem item, Offset base, double h, Paint stroke) {
  final w = h * .5;
  final (segs, leaves, stalks, potColor) = switch (item.id) {
    'plant_bamboo' => (2, 2, 1, const Color(0xFFCFC3FF)),
    'plant_lucky' => (2, 3, 3, const Color(0xFFFFE08A)),
    'plant_grove' => (3, 3, 2, const Color(0xFFFFC9AE)),
    _ => (0, 0, 0, Colors.transparent),
  };
  if (segs == 0) return false;
  final potTop = base.dy - h * .32;
  final sw = stroke.strokeWidth;
  for (var i = 0; i < stalks; i++) {
    final dx = stalks == 1 ? 0.0 : (i - (stalks - 1) / 2) * w * .32;
    final height = h * (item.id == 'plant_grove' ? .85 : .6) * (1 - i * .08);
    paintBamboo(canvas, Offset(base.dx + dx, potTop + 2), height, w * .16,
        segments: segs, leaves: leaves, tilt: (i - (stalks - 1) / 2) * .12, stroke: sw * .8);
  }
  final pot = RRect.fromRectAndRadius(Rect.fromLTRB(base.dx - w * .48, potTop, base.dx + w * .48, base.dy), Radius.circular(w * .12));
  canvas.drawRRect(pot, Paint()..color = potColor);
  canvas.drawRRect(pot, stroke);
  canvas.drawLine(Offset(base.dx - w * .48, potTop + h * .08), Offset(base.dx + w * .48, potTop + h * .08), stroke);
  return true;
}

/// Trang trí thêm cho phòng của bản 5.0+ (vẽ sau nền tường và sàn).
void paintV5Room(Canvas canvas, Size size, String room, bool dark) {
  final w = size.width, h = size.height;
  switch (room) {
    case 'room_bamboo':
      // Ánh nắng sớm xuyên qua rừng tre.
      canvas.drawCircle(
        Offset(w * .25, h * .18),
        w * .36,
        Paint()
          ..shader = RadialGradient(
            colors: [
              (dark ? const Color(0xFF7BE0B8) : const Color(0xFFFFF3B8)).withValues(alpha: dark ? .12 : .35),
              (dark ? const Color(0xFF7BE0B8) : const Color(0xFFFFF3B8)).withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: Offset(w * .25, h * .18), radius: w * .36)),
      );
      for (final (x, hh, tilt) in [(.04, .64, .05), (.12, .50, -.04), (.94, .60, -.06), (.86, .45, .04)]) {
        paintBamboo(canvas, Offset(w * x, h * .73), h * hh, w * .034,
            tilt: tilt, segments: 3, leaves: 3, outline: MamColors.outline.withValues(alpha: dark ? .45 : .72), stroke: 1.5);
      }
    case 'room_lotus':
      final water = Rect.fromLTWH(0, h * .70, w, h * .30);
      canvas.drawRect(
        water,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [Color(0xFF243757), Color(0xFF1A2842)]
                : const [Color(0xFFC9E5FF), Color(0xFFAED7FF)],
          ).createShader(water),
      );
      for (final (x, y, r) in [(.14, .85, .07), (.82, .9, .08), (.66, .8, .05)]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(w * x, h * y + 2), width: w * r * 2, height: h * r * .9),
            Paint()..color = Colors.black.withValues(alpha: .08));
        canvas.drawOval(Rect.fromCenter(center: Offset(w * x, h * y), width: w * r * 2, height: h * r * .9),
            Paint()..color = BambooColors.leaf);
      }
      final flower = Offset(w * .82, h * .84);
      for (var i = 0; i < 5; i++) {
        final a = -math.pi / 2 + (i - 2) * .45;
        canvas.drawOval(Rect.fromCenter(center: flower + Offset(math.cos(a), math.sin(a)) * h * .04, width: h * .045, height: h * .075),
            Paint()..color = const Color(0xFFF7B8CB));
      }
    case 'room_moon':
      final moonC = Offset(w * .78, h * .2);
      canvas.drawCircle(
        moonC,
        h * .22,
        Paint()
          ..shader = RadialGradient(
            colors: [const Color(0xFFFFE8A8).withValues(alpha: .35), const Color(0xFFFFE8A8).withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: moonC, radius: h * .22)),
      );
      canvas.drawCircle(moonC, h * .1, Paint()..color = dark ? const Color(0xFFFFE8A8) : const Color(0xFFFFF0C2));
      canvas.drawCircle(Offset(w * .82, h * .17), h * .08, Paint()..color = dark ? const Color(0xFF2B2E4F) : const Color(0xFFEDEAFF));
      final hill = Path()
        ..moveTo(0, h * .72)
        ..quadraticBezierTo(w * .25, h * .52, w * .5, h * .68)
        ..quadraticBezierTo(w * .75, h * .5, w, h * .66)
        ..lineTo(w, h * .72)
        ..close();
      canvas.drawPath(hill, Paint()..color = (dark ? const Color(0xFF3A3F6E) : const Color(0xFFDCD3FF)));
    case 'room_starry_attic':
      // Xà gỗ gác mái nghiêng + dây đèn vàng ấm + bầu trời đầy sao.
      final beam = Paint()..color = dark ? const Color(0xFF202546) : const Color(0xFF353D6E);
      canvas.drawPath(Path()..moveTo(0, 0)..lineTo(w * .22, 0)..lineTo(0, h * .26)..close(), beam);
      canvas.drawPath(Path()..moveTo(w, 0)..lineTo(w * .78, 0)..lineTo(w, h * .26)..close(), beam);
      final wire = Path()
        ..moveTo(w * .06, h * .14)
        ..quadraticBezierTo(w * .5, h * .24, w * .94, h * .14);
      canvas.drawPath(
        wire,
        Paint()
          ..color = const Color(0xFF9EA6D9).withValues(alpha: .55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      for (var i = 0; i < 7; i++) {
        final t = (i + 1) / 8;
        final x = w * (.06 + .88 * t);
        final y = h * (.14 + .05 * math.sin(t * math.pi));
        canvas.drawCircle(
          Offset(x, y),
          10,
          Paint()
            ..shader = RadialGradient(
              colors: [const Color(0xFFFFE599).withValues(alpha: .42), const Color(0xFFFFE599).withValues(alpha: 0)],
            ).createShader(Rect.fromCircle(center: Offset(x, y), radius: 10)),
        );
        canvas.drawCircle(Offset(x, y), 3.0, Paint()..color = const Color(0xFFFFF0B8));
      }
      for (final (sx, sy, sr) in [(.42, .10, 2.2), (.54, .08, 1.8), (.61, .14, 1.5), (.37, .24, 1.6), (.74, .21, 2.0)]) {
        canvas.drawCircle(Offset(w * sx, h * sy), sr, Paint()..color = const Color(0xFFFFF5CC).withValues(alpha: .85));
      }
    case 'room_cozy_cafe':
      // Lam gỗ ấm phía dưới tường + đèn thả trần vàng ấm.
      final wainscot = Rect.fromLTWH(0, h * .52, w, h * .18);
      canvas.drawRect(
        wainscot,
        Paint()..color = (dark ? const Color(0xFF3E2D24) : const Color(0xFFEBC9A7)).withValues(alpha: .55),
      );
      final lineP = Paint()
        ..color = (dark ? const Color(0xFF5A4033) : const Color(0xFFD2A478)).withValues(alpha: .45)
        ..strokeWidth = 1.2;
      for (var x = w * .08; x < w; x += w * .09) {
        canvas.drawLine(Offset(x, h * .52), Offset(x, h * .70), lineP);
      }
      // Đèn thả trần ở giữa trên.
      final lamp = Offset(w * .5, h * .16);
      canvas.drawLine(Offset(w * .5, 0), lamp, Paint()..color = MamColors.outline.withValues(alpha: .5)..strokeWidth = 1.8);
      canvas.drawCircle(
        lamp.translate(0, h * .05),
        w * .24,
        Paint()
          ..shader = RadialGradient(
            colors: [const Color(0xFFFFD88A).withValues(alpha: dark ? .26 : .34), const Color(0xFFFFD88A).withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: lamp.translate(0, h * .05), radius: w * .24)),
      );
      final shade = Path()
        ..moveTo(lamp.dx - w * .07, lamp.dy + h * .05)
        ..quadraticBezierTo(lamp.dx, lamp.dy - h * .04, lamp.dx + w * .07, lamp.dy + h * .05)
        ..close();
      canvas.drawPath(shade, Paint()..color = dark ? const Color(0xFF7B4B31) : const Color(0xFFB56A42));
      canvas.drawCircle(lamp.translate(0, h * .055), h * .02, Paint()..color = const Color(0xFFFFF0B8));
    case 'room_spring_meadow':
      // Đồi cỏ mùa xuân nhiều tầng + bông hoa pastel nhỏ.
      final farHill = Path()
        ..moveTo(0, h * .72)
        ..quadraticBezierTo(w * .28, h * .48, w * .58, h * .64)
        ..quadraticBezierTo(w * .82, h * .52, w, h * .62)
        ..lineTo(w, h * .72)
        ..close();
      canvas.drawPath(farHill, Paint()..color = dark ? const Color(0xFF285240) : const Color(0xFFB7EAD0));
      final nearHill = Path()
        ..moveTo(0, h * .74)
        ..quadraticBezierTo(w * .36, h * .60, w * .68, h * .70)
        ..quadraticBezierTo(w * .88, h * .62, w, h * .70)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(
        nearHill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [Color(0xFF2D6048), Color(0xFF1E4433)]
                : const [Color(0xFF9BE4BA), Color(0xFF7CD5A4)],
          ).createShader(Rect.fromLTWH(0, h * .6, w, h * .4)),
      );
      for (final (fx, fy, col) in [
        (.14, .82, const Color(0xFFFFB5C8)),
        (.24, .76, const Color(0xFFFFF1A8)),
        (.75, .79, const Color(0xFFFFD1DC)),
        (.84, .87, const Color(0xFFFFFFFF)),
        (.32, .90, const Color(0xFFFFE099)),
      ]) {
        canvas.drawCircle(Offset(w * fx, h * fy), 4.0, Paint()..color = col);
        canvas.drawCircle(Offset(w * fx, h * fy), 1.6, Paint()..color = const Color(0xFFFFB74D));
      }
  }
}

/// Gấu trúc mẫu (khi người dùng chưa nuôi bé nào).
Pet defaultPanda(DateTime at) => Pet(species: 'panda', name: 'Gấu trúc', coat: 'p_classic', adoptedAt: at, growth: 80);
