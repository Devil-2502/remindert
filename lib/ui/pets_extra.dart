import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/companion_models.dart';
import 'cat.dart' show CatMood, paintItemArt;
import 'companion.dart' show MamColors;

const _outline = MamColors.outline;

Paint _stroke([double w = 2.1]) => Paint()
  ..color = _outline
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _softShadow(Canvas canvas, Offset center, double w, double h) {
  final r = Rect.fromCenter(center: center, width: w, height: h);
  canvas.drawOval(
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [_outline.withValues(alpha: .16), _outline.withValues(alpha: 0)],
      ).createShader(r),
  );
}

void _blush(Canvas canvas, Offset c, {double w = 10.5, double h = 6.5}) {
  final r = Rect.fromCenter(center: c, width: w, height: h);
  canvas.drawOval(
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [MamColors.cheek.withValues(alpha: .86), MamColors.cheek.withValues(alpha: 0)],
      ).createShader(r),
  );
}

void _jewelEye(Canvas canvas, Offset c, double r, {Color tint = const Color(0xFFA48EFF)}) {
  canvas.drawCircle(c, r, Paint()..color = _outline);
  canvas.drawArc(
    Rect.fromCircle(center: c, radius: r * .72),
    0.35,
    math.pi - 0.7,
    false,
    Paint()
      ..color = tint.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .28
      ..strokeCap = StrokeCap.round,
  );
  canvas.drawCircle(c.translate(-r * .3, -r * .3), r * .38, Paint()..color = Colors.white);
  canvas.drawCircle(c.translate(r * .3, r * .26), r * .18, Paint()..color = Colors.white.withValues(alpha: .9));
}

void _arcEye(Canvas canvas, Offset c, Paint s, {required bool up}) {
  canvas.drawArc(Rect.fromCenter(center: c, width: 7.4, height: 6.2), up ? math.pi + .3 : .3, math.pi - .6, false, s);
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

void _heart(Canvas canvas, Offset c, double r) {
  final p = Path()
    ..moveTo(c.dx, c.dy + r)
    ..cubicTo(c.dx - r * 1.4, c.dy, c.dx - r * 1.2, c.dy - r * 1.2, c.dx, c.dy - r * .3)
    ..cubicTo(c.dx + r * 1.2, c.dy - r * 1.2, c.dx + r * 1.4, c.dy, c.dx, c.dy + r)
    ..close();
  canvas.drawPath(p, Paint()..color = MamColors.cheek);
  canvas.drawPath(p, _stroke(1.4));
}

void _zz(Canvas canvas, Offset at) {
  final z = Paint()
    ..color = MamColors.sparkle
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.1
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  for (final (dx, dy, r) in [(0.0, 0.0, 3.8), (8.5, -9.0, 2.8)]) {
    final x = at.dx + dx, y = at.dy + dy;
    canvas.drawPath(Path()..moveTo(x - r, y - r)..lineTo(x + r, y - r)..lineTo(x - r, y + r)..lineTo(x + r, y + r), z);
  }
}

void _book(Canvas canvas, Offset c, Paint s) {
  final l = RRect.fromRectAndRadius(Rect.fromLTWH(c.dx - 11, c.dy - 6, 11, 12), const Radius.circular(2));
  final r = RRect.fromRectAndRadius(Rect.fromLTWH(c.dx, c.dy - 6, 11, 12), const Radius.circular(2));
  canvas.drawRRect(l, Paint()..color = const Color(0xFFFFFEFB));
  canvas.drawRRect(r, Paint()..color = const Color(0xFFF3ECFF));
  canvas.drawRRect(l, s..strokeWidth = 1.6);
  canvas.drawRRect(r, s);
  s.strokeWidth = 2.1;
}

void _bowl(Canvas canvas, Offset c, Paint s) {
  final p = Path()
    ..moveTo(c.dx - 11, c.dy - 4)
    ..lineTo(c.dx + 11, c.dy - 4)
    ..lineTo(c.dx + 8, c.dy + 4)
    ..lineTo(c.dx - 8, c.dy + 4)
    ..close();
  canvas.drawPath(p, Paint()..color = const Color(0xFF9C8AF2));
  canvas.drawPath(p, s..strokeWidth = 1.7);
  s.strokeWidth = 2.1;
}

void _neckAccessory(Canvas canvas, String? acc, Offset head, double headR, Paint stroke) {
  if (acc == 'acc_bell' || acc == 'acc_collar') {
    final y = head.dy + headR * .84;
    final band = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(head.dx, y), width: headR * 1.45, height: 5.5), const Radius.circular(3));
    canvas.drawRRect(band, Paint()..color = const Color(0xFF7C6FE6));
    canvas.drawRRect(band, stroke..strokeWidth = 1.6);
    canvas.drawCircle(Offset(head.dx, y + 3.5), 3.1, Paint()..color = const Color(0xFFFFD166));
    canvas.drawCircle(Offset(head.dx, y + 3.5), 3.1, stroke);
    stroke.strokeWidth = 2.1;
  } else if (acc == 'acc_dog_bone') {
    final y = head.dy + headR * .84;
    final band = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(head.dx, y), width: headR * 1.48, height: 5.5), const Radius.circular(3));
    canvas.drawRRect(band, Paint()..color = const Color(0xFFE8772E));
    canvas.drawRRect(band, stroke..strokeWidth = 1.6);
    // Mặt dây chuyền hình khúc xương nhỏ.
    final bc = Offset(head.dx, y + 4.0);
    final boneFill = Paint()..color = const Color(0xFFFFF7EC);
    for (final dx in [-3.4, 3.4]) {
      for (final dy in [-1.2, 1.2]) {
        canvas.drawCircle(bc.translate(dx, dy), 1.6, boneFill);
        canvas.drawCircle(bc.translate(dx, dy), 1.6, stroke..strokeWidth = 1.2);
      }
    }
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: bc, width: 7.2, height: 2.8), const Radius.circular(1.4)), boneFill);
    stroke.strokeWidth = 2.1;
  } else if (acc == 'acc_scarf' || acc == 'acc_panda_scarf' || acc == 'acc_fox_scarf') {
    final color = acc == 'acc_fox_scarf'
        ? const Color(0xFFD8643C)
        : (acc == 'acc_panda_scarf' ? const Color(0xFFFFB48A) : MamColors.leaf);
    final y = head.dy + headR * .84;
    final band = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(head.dx, y), width: headR * 1.6, height: 6.5), const Radius.circular(3.5));
    canvas.drawRRect(band, Paint()..color = color);
    canvas.drawRRect(band, stroke..strokeWidth = 1.6);
    final tail = RRect.fromRectAndRadius(Rect.fromLTWH(head.dx + headR * .28, y + 1, 6, 12), const Radius.circular(3));
    canvas.drawRRect(tail, Paint()..color = color);
    if (acc == 'acc_fox_scarf') {
      canvas.drawLine(Offset(head.dx + headR * .28 + 1, y + 9), Offset(head.dx + headR * .28 + 5, y + 9),
          Paint()..color = const Color(0xFFFFD166)..strokeWidth = 2.0);
    }
    canvas.drawRRect(tail, stroke);
    stroke.strokeWidth = 2.1;
  }
}

void _headAccessory(Canvas canvas, String? acc, Offset head, double headR, Paint stroke) {
  if (acc == 'acc_bow' || acc == 'acc_leaf_bow') {
    final c = head.translate(headR * .45, -headR * .78);
    final color = acc == 'acc_leaf_bow' ? MamColors.leaf : MamColors.cheek;
    for (final s in [-1.0, 1.0]) {
      canvas.drawOval(Rect.fromCenter(center: c.translate(s * 5.2, 0), width: 7.5, height: 5.2), Paint()..color = color);
      canvas.drawOval(Rect.fromCenter(center: c.translate(s * 5.2, 0), width: 7.5, height: 5.2), stroke..strokeWidth = 1.5);
    }
    canvas.drawCircle(c, 2.5, Paint()..color = const Color(0xFFFFB48A));
    canvas.drawCircle(c, 2.5, stroke);
    stroke.strokeWidth = 2.1;
  } else if (acc == 'acc_beanie' || acc == 'acc_hat') {
    final top = head.translate(0, -headR * .92);
    final dome = Path()
      ..moveTo(top.dx - 13, top.dy + 5)
      ..quadraticBezierTo(top.dx, top.dy - 12, top.dx + 13, top.dy + 5)
      ..close();
    canvas.drawPath(dome, Paint()..color = const Color(0xFF9C8AF2));
    canvas.drawPath(dome, stroke..strokeWidth = 1.6);
    canvas.drawCircle(top.translate(0, -5), 3.2, Paint()..color = Colors.white);
    canvas.drawCircle(top.translate(0, -5), 3.2, stroke);
    stroke.strokeWidth = 2.1;
  } else if (acc == 'acc_nonla') {
    final top = head.translate(0, -headR * .9);
    final cone = Path()
      ..moveTo(top.dx - 16, top.dy + 5)
      ..lineTo(top.dx, top.dy - 10)
      ..lineTo(top.dx + 16, top.dy + 5)
      ..close();
    canvas.drawPath(cone, Paint()..color = const Color(0xFFF3D48B));
    canvas.drawPath(cone, stroke..strokeWidth = 1.6);
    stroke.strokeWidth = 2.1;
  } else if (acc == 'acc_dog_cap') {
    final top = head.translate(0, -headR * .88);
    final dome = Path()
      ..moveTo(top.dx - 13, top.dy + 5)
      ..quadraticBezierTo(top.dx, top.dy - 10, top.dx + 13, top.dy + 5)
      ..close();
    canvas.drawPath(dome, Paint()..color = const Color(0xFF5B4BDB));
    canvas.drawPath(dome, stroke..strokeWidth = 1.6);
    final visor = RRect.fromRectAndRadius(Rect.fromLTWH(top.dx - 2, top.dy + 2, 19, 4.5), const Radius.circular(2.5));
    canvas.drawRRect(visor, Paint()..color = const Color(0xFFFFD166));
    canvas.drawRRect(visor, stroke);
    stroke.strokeWidth = 2.1;
  } else if (acc == 'acc_rabbit_headphones') {
    // Vòng tai nghe qua đỉnh đầu + 2 chụp tai pastel hai bên.
    final band = Paint()
      ..color = const Color(0xFFB9A7FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCenter(center: head.translate(0, -2), width: headR * 2.25, height: headR * 2.05), math.pi + .15, math.pi - .3, false, band);
    for (final side in [-1.0, 1.0]) {
      final cup = RRect.fromRectAndRadius(Rect.fromCenter(center: head.translate(side * headR * 1.12, 0), width: 6.8, height: 12.5), const Radius.circular(3.4));
      canvas.drawRRect(cup, Paint()..color = MamColors.cheek);
      canvas.drawRRect(cup, stroke..strokeWidth = 1.5);
    }
    stroke.strokeWidth = 2.1;
  } else if (acc == 'acc_rabbit_carrot') {
    final c = head.translate(headR * .45, -headR * .78);
    final car = Path()
      ..moveTo(c.dx - 6, c.dy + 3)
      ..lineTo(c.dx + 4, c.dy - 4)
      ..lineTo(c.dx + 6, c.dy + 2)
      ..close();
    canvas.drawPath(car, Paint()..color = const Color(0xFFFF9654));
    canvas.drawPath(car, stroke..strokeWidth = 1.4);
    canvas.drawLine(c.translate(5, -1), c.translate(9, -5), Paint()..color = MamColors.leafDark..strokeWidth = 1.8..strokeCap = StrokeCap.round);
    stroke.strokeWidth = 2.1;
  } else if (acc == 'acc_fox_glasses') {
    final g = Paint()
      ..color = _outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65;
    final lens = Paint()..color = const Color(0xFFB9A7FF).withValues(alpha: .22);
    final l = head.translate(-headR * .42, headR * .02);
    final r = head.translate(headR * .42, headR * .02);
    for (final c in [l, r]) {
      canvas.drawCircle(c, 5.8, lens);
      canvas.drawCircle(c, 5.8, g);
    }
    canvas.drawLine(l.translate(5.8, 0), r.translate(-5.8, 0), g);
  } else if (acc == 'acc_crown' || acc == 'acc_flower') {
    for (var i = -1; i <= 1; i++) {
      final p = head.translate(i * 9.0, -headR * .86 + i.abs() * 2);
      canvas.drawCircle(p, 4.0, Paint()..color = i == 0 ? MamColors.cheek : const Color(0xFFFFD166));
      canvas.drawCircle(p, 4.0, stroke..strokeWidth = 1.4);
      canvas.drawCircle(p, 1.5, Paint()..color = Colors.white);
    }
    stroke.strokeWidth = 2.1;
  }
}

void _drawToy(Canvas canvas, Pet pet, CatMood mood, double bodyW, double ground, double? t, double phase, bool showToy) {
  if (mood != CatMood.play && !showToy) return;
  final toy = itemById(pet.toy) ?? itemById('toy_ball')!;
  final bounce = t == null ? 0.0 : math.sin(phase * 2).abs() * 4.5;
  final at = mood == CatMood.play ? Offset(50 + bodyW / 2 + 12, ground - 8 - bounce) : Offset(50 + bodyW / 2 + 10, ground - 6);
  paintItemArt(canvas, toy, at, 13);
}

// ---------------------------------------------------------------------------
// 1. Bé Cún (Shiba / Corgi) — đuôi vẫy nhanh vui vẻ, lông mày chấm kem đáng yêu
// ---------------------------------------------------------------------------

class DogPainter extends CustomPainter {
  DogPainter(this.pet, this.mood, {this.t, this.showToy = false});
  final Pet pet;
  final CatMood mood;
  final double? t;
  final bool showToy;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    final coat = coatById(pet.coat);
    final base = Color(coat.base);
    final shade = Color(coat.shade);
    final belly = Color(coat.belly);
    final stage = pet.stage.clamp(0, 2);
    final grow = const [0.82, 0.91, 1.0][stage];
    const ground = 90.0;
    canvas.translate(50, 92);
    canvas.scale(grow);
    canvas.translate(-50, -92);

    final phase = (t ?? 0) * 2 * math.pi;
    final fastWag = mood == CatMood.happy || mood == CatMood.play || mood == CatMood.celebrate;
    final wag = t == null ? 0.0 : math.sin(phase * (fastWag ? 3 : 1)) * (fastWag ? 0.34 : 0.18);
    final breathe = t == null ? 0.0 : math.sin(phase) * 0.7;
    final hop = t != null && (mood == CatMood.play || mood == CatMood.celebrate) ? -math.sin(phase * 2).abs() * 3.0 : 0.0;
    final blink = t != null && (t! % 0.5) > 0.47;

    final headR = const [21.0, 19.5, 18.5][stage];
    final bodyW = const [31.0, 37.0, 43.0][stage];
    final bodyH = const [22.0, 27.5, 31.5][stage] + breathe;
    final bodyTop = ground - bodyH + hop;
    var head = Offset(50, bodyTop - headR * 0.44);
    if (mood == CatMood.eat) head = head.translate(0, 3.5);
    if (mood == CatMood.sleep) head = head.translate(0, 2);

    final stroke = _stroke();
    final fill = Paint()..style = PaintingStyle.fill;

    _softShadow(canvas, const Offset(50, ground + 2), bodyW + 24, 8);

    // Đuôi xù cong vẫy phía sau.
    canvas.save();
    canvas.translate(50 + bodyW * .36, ground - 10 + hop);
    canvas.rotate(wag);
    final tail = Path()
      ..moveTo(0, 0)
      ..cubicTo(14, -2, 18, -15, 7, -18)
      ..cubicTo(1, -19, 1, -10, 6, -9);
    canvas.drawPath(tail, Paint()..color = _outline..style = PaintingStyle.stroke..strokeWidth = 10..strokeCap = StrokeCap.round);
    canvas.drawPath(tail, Paint()..color = base..style = PaintingStyle.stroke..strokeWidth = 6..strokeCap = StrokeCap.round);
    canvas.restore();

    // Thân tròn mũm mĩm.
    final body = Path()
      ..moveTo(50 - bodyW / 2, ground + hop)
      ..cubicTo(50 - bodyW / 2 - 2, ground - bodyH * .55 + hop, 50 - bodyW * .3, bodyTop, 50, bodyTop)
      ..cubicTo(50 + bodyW * .3, bodyTop, 50 + bodyW / 2 + 2, ground - bodyH * .55 + hop, 50 + bodyW / 2, ground + hop)
      ..close();
    final bodyRect = Rect.fromLTRB(50 - bodyW / 2 - 2, bodyTop, 50 + bodyW / 2 + 2, ground + hop);
    canvas.drawPath(
      body,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 1.05,
          colors: [Color.lerp(base, Colors.white, .25)!, base, shade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(bodyRect),
    );
    canvas.save();
    canvas.clipPath(body);
    canvas.drawOval(Rect.fromCenter(center: Offset(50, ground - bodyH * .38 + hop), width: bodyW * .56, height: bodyH * .82), fill..color = belly);
    canvas.restore();
    canvas.drawPath(body, stroke);

    // Chân trước.
    final pawY = ground - 3 + hop;
    for (final dx in [-7.5, 7.5]) {
      final raised = (mood == CatMood.play && dx > 0) || mood == CatMood.celebrate;
      final c = raised ? Offset(50 + dx * 1.65, pawY - bodyH * .55) : Offset(50 + dx, pawY);
      final r = Rect.fromCenter(center: c, width: 9.5, height: 7.2);
      canvas.drawOval(r, fill..color = belly);
      canvas.drawOval(r, stroke..strokeWidth = 1.9);
    }
    stroke.strokeWidth = 2.1;

    _neckAccessory(canvas, pet.accessory, head, headR, stroke);

    // Tai cún tam giác bo tròn (hơi vểnh, nhún nhẹ theo nhịp).
    for (final side in [-1.0, 1.0]) {
      final earTilt = (mood == CatMood.sleep ? 0.18 : 0.0) + (t == null ? 0.0 : math.sin(phase) * 0.04);
      final a = -math.pi / 2 + side * (0.68 + earTilt);
      final tip = head + Offset(math.cos(a), math.sin(a)) * (headR + 8.5);
      final b1 = head + Offset(math.cos(a - .44), math.sin(a - .44)) * (headR - 2);
      final b2 = head + Offset(math.cos(a + .44), math.sin(a + .44)) * (headR - 2);
      final ear = Path()
        ..moveTo(b1.dx, b1.dy)
        ..quadraticBezierTo(tip.dx - side * 2, tip.dy + 1, tip.dx, tip.dy)
        ..quadraticBezierTo(tip.dx + side * 2, tip.dy + 2, b2.dx, b2.dy)
        ..close();
      canvas.drawPath(ear, fill..color = base);
      canvas.drawPath(ear, stroke);
      final inner = Path()
        ..moveTo(b1.dx + (tip.dx - b1.dx) * .28, b1.dy + (tip.dy - b1.dy) * .28 + 1.5)
        ..lineTo(tip.dx + (head.dx - tip.dx) * .28, tip.dy + (head.dy - tip.dy) * .28)
        ..lineTo(b2.dx + (tip.dx - b2.dx) * .28, b2.dy + (tip.dy - b2.dy) * .28 + 1.5)
        ..close();
      canvas.drawPath(inner, fill..color = MamColors.cheek.withValues(alpha: .72));
    }

    // Đầu tròn + má kem đặc trưng của Shiba/Corgi.
    final headRect = Rect.fromCenter(center: head, width: headR * 2.26, height: headR * 1.94);
    canvas.drawOval(
      headRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.46),
          radius: 1.06,
          colors: [Color.lerp(base, Colors.white, .28)!, base, shade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(headRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(headRect));
    // Mảng má và mõm kem sáng.
    canvas.drawOval(Rect.fromCenter(center: head.translate(-headR * .42, headR * .5), width: headR * 1.15, height: headR * .95), fill..color = belly);
    canvas.drawOval(Rect.fromCenter(center: head.translate(headR * .42, headR * .5), width: headR * 1.15, height: headR * .95), fill..color = belly);
    canvas.drawOval(Rect.fromCenter(center: head.translate(0, headR * .58), width: headR * 1.25, height: headR * .85), fill..color = belly);
    // Vệt sáng mềm trên trán.
    canvas.save();
    canvas.translate(head.dx - headR * .36, head.dy - headR * .56);
    canvas.rotate(-0.38);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: headR * .46, height: headR * .2), Paint()..color = Colors.white.withValues(alpha: .42));
    canvas.restore();
    canvas.restore();
    canvas.drawOval(headRect, stroke);

    // Chấm lông mày kem kiểu Shiba.
    for (final side in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: head.translate(side * headR * .36, -headR * .34), width: 4.2, height: 2.6),
        fill..color = belly,
      );
    }

    // Má hồng tán mềm.
    _blush(canvas, head.translate(-headR * .62, headR * .34));
    _blush(canvas, head.translate(headR * .62, headR * .34));

    // Mắt long lanh.
    final eyeL = head.translate(-headR * .4, headR * .02);
    final eyeR = head.translate(headR * .4, headR * .02);
    final eyeR0 = const [3.9, 3.6, 3.4][stage];
    switch (mood) {
      case CatMood.happy || CatMood.celebrate || CatMood.eat:
        _arcEye(canvas, eyeL, stroke, up: true);
        _arcEye(canvas, eyeR, stroke, up: true);
      case CatMood.sleep:
        _arcEye(canvas, eyeL.translate(0, 1), stroke, up: false);
        _arcEye(canvas, eyeR.translate(0, 1), stroke, up: false);
      case CatMood.focus:
        canvas.drawOval(Rect.fromCenter(center: eyeL.translate(0, 2), width: eyeR0 * 1.8, height: eyeR0 * 1.2), fill..color = _outline);
        canvas.drawOval(Rect.fromCenter(center: eyeR.translate(0, 2), width: eyeR0 * 1.8, height: eyeR0 * 1.2), fill..color = _outline);
      default:
        if (blink) {
          canvas.drawLine(eyeL.translate(-3, 0), eyeL.translate(3, 0), stroke);
          canvas.drawLine(eyeR.translate(-3, 0), eyeR.translate(3, 0), stroke);
        } else {
          _jewelEye(canvas, eyeL, eyeR0);
          _jewelEye(canvas, eyeR, eyeR0);
        }
    }

    // Mũi bóng & miệng cười (có lưỡi hồng khi vui/chơi).
    final nose = head.translate(0, headR * .28);
    canvas.drawOval(Rect.fromCenter(center: nose, width: 5.4, height: 3.8), Paint()..color = _outline);
    canvas.drawCircle(nose.translate(-1.0, -0.7), 0.75, Paint()..color = Colors.white.withValues(alpha: .78));
    final m = _stroke(1.7);
    if (mood == CatMood.happy || mood == CatMood.play || mood == CatMood.celebrate) {
      final mouth = Path()
        ..moveTo(nose.dx - 3.8, nose.dy + 2.5)
        ..quadraticBezierTo(nose.dx, nose.dy + 9.2, nose.dx + 3.8, nose.dy + 2.5)
        ..close();
      canvas.drawPath(mouth, Paint()..color = const Color(0xFF8B3A5E));
      canvas.save();
      canvas.clipPath(mouth);
      canvas.drawOval(Rect.fromCenter(center: nose.translate(0, 7.2), width: 5.5, height: 4.5), Paint()..color = const Color(0xFFF48FB1));
      canvas.restore();
      canvas.drawPath(mouth, m);
    } else if (mood == CatMood.sleep) {
      canvas.drawLine(nose.translate(-1.5, 3.2), nose.translate(1.5, 3.2), m);
    } else {
      canvas.drawArc(Rect.fromCenter(center: nose.translate(-2.1, 2.7), width: 4.2, height: 3.6), 0, math.pi, false, m);
      canvas.drawArc(Rect.fromCenter(center: nose.translate(2.1, 2.7), width: 4.2, height: 3.6), 0, math.pi, false, m);
    }

    _headAccessory(canvas, pet.accessory, head, headR, stroke);

    switch (mood) {
      case CatMood.focus:
        _book(canvas, Offset(50, ground - 9), stroke);
      case CatMood.eat:
        _bowl(canvas, Offset(50, ground - 1), stroke);
      case CatMood.sleep:
        _zz(canvas, head.translate(headR + 5, -headR - 2));
      case CatMood.celebrate:
        _sparkle(canvas, const Offset(15, 28), 4.5);
        _sparkle(canvas, const Offset(86, 24), 4);
      case CatMood.happy:
        _heart(canvas, head.translate(headR + 5, -headR - 3), 4.5);
      default:
        break;
    }
    _drawToy(canvas, pet, mood, bodyW, ground, t, phase, showToy);
    canvas.restore();
  }

  @override
  bool shouldRepaint(DogPainter old) => old.pet != pet || old.mood != mood || old.t != t || old.showToy != showToy;
}

// ---------------------------------------------------------------------------
// 2. Bé Thỏ Bông — đôi tai dài nhún nhảy theo nhịp, đuôi bông tròn
// ---------------------------------------------------------------------------

class RabbitPainter extends CustomPainter {
  RabbitPainter(this.pet, this.mood, {this.t, this.showToy = false});
  final Pet pet;
  final CatMood mood;
  final double? t;
  final bool showToy;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    final coat = coatById(pet.coat);
    final base = Color(coat.base);
    final shade = Color(coat.shade);
    final belly = Color(coat.belly);
    final stage = pet.stage.clamp(0, 2);
    final grow = const [0.82, 0.91, 1.0][stage];
    const ground = 91.0;
    canvas.translate(50, 92);
    canvas.scale(grow);
    canvas.translate(-50, -92);

    final phase = (t ?? 0) * 2 * math.pi;
    final breathe = t == null ? 0.0 : math.sin(phase) * 0.65;
    final earSway = t == null ? 0.0 : math.sin(phase * 2) * 0.09;
    final hop = t != null && (mood == CatMood.play || mood == CatMood.celebrate || mood == CatMood.happy)
        ? -math.sin(phase * 2).abs() * 3.5
        : 0.0;
    final blink = t != null && (t! % 0.5) > 0.47;

    final headR = const [19.0, 18.0, 17.2][stage];
    final bodyW = const [30.0, 35.0, 40.0][stage];
    final bodyH = const [22.0, 26.5, 30.0][stage] + breathe;
    final bodyTop = ground - bodyH + hop;
    var head = Offset(50, bodyTop - headR * 0.42);
    if (mood == CatMood.eat) head = head.translate(0, 3);
    if (mood == CatMood.sleep) head = head.translate(0, 2.5);

    final stroke = _stroke();
    final fill = Paint()..style = PaintingStyle.fill;

    _softShadow(canvas, const Offset(50, ground + 2), bodyW + 22, 7.5);

    // Đuôi bông tròn nhỏ bên hông.
    final tailC = Offset(50 + bodyW * .48, ground - 9 + hop + (t == null ? 0 : math.sin(phase * 2) * 0.8));
    canvas.drawCircle(tailC, 5.5, fill..color = belly);
    canvas.drawCircle(tailC, 5.5, stroke);

    // Thân tròn mũm mĩm.
    final body = Path()
      ..moveTo(50 - bodyW / 2, ground + hop)
      ..cubicTo(50 - bodyW / 2 - 2, ground - bodyH * .55 + hop, 50 - bodyW * .3, bodyTop, 50, bodyTop)
      ..cubicTo(50 + bodyW * .3, bodyTop, 50 + bodyW / 2 + 2, ground - bodyH * .55 + hop, 50 + bodyW / 2, ground + hop)
      ..close();
    final bodyRect = Rect.fromLTRB(50 - bodyW / 2 - 2, bodyTop, 50 + bodyW / 2 + 2, ground + hop);
    canvas.drawPath(
      body,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 1.05,
          colors: [Color.lerp(base, Colors.white, .35)!, base, shade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(bodyRect),
    );
    canvas.save();
    canvas.clipPath(body);
    canvas.drawOval(Rect.fromCenter(center: Offset(50, ground - bodyH * .38 + hop), width: bodyW * .5, height: bodyH * .76), fill..color = belly);
    canvas.restore();
    canvas.drawPath(body, stroke);

    // Chân nhỏ.
    final pawY = ground - 3 + hop;
    for (final dx in [-6.8, 6.8]) {
      final raised = (mood == CatMood.play && dx > 0) || mood == CatMood.celebrate;
      final c = raised ? Offset(50 + dx * 1.6, pawY - bodyH * .52) : Offset(50 + dx, pawY);
      final r = Rect.fromCenter(center: c, width: 8.6, height: 6.5);
      canvas.drawOval(r, fill..color = belly);
      canvas.drawOval(r, stroke..strokeWidth = 1.9);
    }
    stroke.strokeWidth = 2.1;

    _neckAccessory(canvas, pet.accessory, head, headR, stroke);

    // Đôi tai thỏ dài bồng bềnh (vẫy nhẹ theo nhịp, cụp nhẹ khi ngủ).
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      final root = head.translate(side * headR * .42, -headR * .75);
      canvas.translate(root.dx, root.dy);
      final tilt = side * (mood == CatMood.sleep ? 0.55 : 0.16) + (side > 0 ? earSway : -earSway * .7);
      canvas.rotate(tilt);
      final earRect = Rect.fromCenter(center: const Offset(0, -13), width: 10.5, height: 27);
      canvas.drawOval(
        earRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(base, Colors.white, .3)!, base, shade],
          ).createShader(earRect),
      );
      final innerRect = Rect.fromCenter(center: const Offset(0, -12), width: 5.2, height: 19);
      canvas.drawOval(
        innerRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [MamColors.cheek.withValues(alpha: .88), const Color(0xFFFFD4DC)],
          ).createShader(innerRect),
      );
      canvas.drawOval(earRect, stroke);
      canvas.restore();
    }

    // Đầu thỏ tròn phúng phính.
    final headRect = Rect.fromCenter(center: head, width: headR * 2.28, height: headR * 1.92);
    canvas.drawOval(
      headRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.45),
          radius: 1.08,
          colors: [Color.lerp(base, Colors.white, .4)!, base, shade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(headRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(headRect));
    canvas.save();
    canvas.translate(head.dx - headR * .38, head.dy - headR * .54);
    canvas.rotate(-0.38);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: headR * .46, height: headR * .2), Paint()..color = Colors.white.withValues(alpha: .55));
    canvas.restore();
    canvas.restore();
    canvas.drawOval(headRect, stroke);

    // Má hồng tán mềm.
    _blush(canvas, head.translate(-headR * .62, headR * .34));
    _blush(canvas, head.translate(headR * .62, headR * .34));

    // Mắt long lanh.
    final eyeL = head.translate(-headR * .4, headR * .04);
    final eyeR = head.translate(headR * .4, headR * .04);
    final eyeR0 = const [3.8, 3.6, 3.4][stage];
    switch (mood) {
      case CatMood.happy || CatMood.celebrate || CatMood.eat:
        _arcEye(canvas, eyeL, stroke, up: true);
        _arcEye(canvas, eyeR, stroke, up: true);
      case CatMood.sleep:
        _arcEye(canvas, eyeL.translate(0, 1), stroke, up: false);
        _arcEye(canvas, eyeR.translate(0, 1), stroke, up: false);
      case CatMood.focus:
        canvas.drawOval(Rect.fromCenter(center: eyeL.translate(0, 2), width: eyeR0 * 1.8, height: eyeR0 * 1.2), fill..color = _outline);
        canvas.drawOval(Rect.fromCenter(center: eyeR.translate(0, 2), width: eyeR0 * 1.8, height: eyeR0 * 1.2), fill..color = _outline);
      default:
        if (blink) {
          canvas.drawLine(eyeL.translate(-3, 0), eyeL.translate(3, 0), stroke);
          canvas.drawLine(eyeR.translate(-3, 0), eyeR.translate(3, 0), stroke);
        } else {
          _jewelEye(canvas, eyeL, eyeR0, tint: const Color(0xFFF48FB1));
          _jewelEye(canvas, eyeR, eyeR0, tint: const Color(0xFFF48FB1));
        }
    }

    // Mũi hồng nhỏ xinh + miệng chữ Y.
    final twitch = t == null ? 0.0 : math.sin(phase * 4) * 0.35;
    final nose = head.translate(0, headR * .28 + twitch);
    canvas.drawOval(Rect.fromCenter(center: nose, width: 4.2, height: 2.8), Paint()..color = const Color(0xFFE5789B));
    canvas.drawCircle(nose.translate(-0.7, -0.5), 0.55, Paint()..color = Colors.white.withValues(alpha: .8));
    final m = _stroke(1.65);
    canvas.drawLine(nose.translate(0, 1.4), nose.translate(0, 3.2), m);
    canvas.drawArc(Rect.fromCenter(center: nose.translate(-2.0, 3.2), width: 4.0, height: 3.4), 0, math.pi, false, m);
    canvas.drawArc(Rect.fromCenter(center: nose.translate(2.0, 3.2), width: 4.0, height: 3.4), 0, math.pi, false, m);

    _headAccessory(canvas, pet.accessory, head, headR, stroke);

    switch (mood) {
      case CatMood.focus:
        _book(canvas, Offset(50, ground - 9), stroke);
      case CatMood.eat:
        // Củ cà rốt nhỏ xinh.
        final car = Path()
          ..moveTo(50, ground - 1)
          ..lineTo(59, ground - 11)
          ..lineTo(63, ground - 7)
          ..close();
        canvas.drawPath(car, Paint()..color = const Color(0xFFFF9654));
        canvas.drawPath(car, stroke..strokeWidth = 1.6);
        canvas.drawLine(Offset(61, ground - 9), Offset(65, ground - 13), Paint()..color = MamColors.leafDark..strokeWidth = 2..strokeCap = StrokeCap.round);
        stroke.strokeWidth = 2.1;
      case CatMood.sleep:
        _zz(canvas, head.translate(headR + 5, -headR - 2));
      case CatMood.celebrate:
        _sparkle(canvas, const Offset(14, 30), 4.5);
        _sparkle(canvas, const Offset(86, 26), 4);
      case CatMood.happy:
        _heart(canvas, head.translate(headR + 5, -headR - 4), 4.5);
      default:
        break;
    }
    _drawToy(canvas, pet, mood, bodyW, ground, t, phase, showToy);
    canvas.restore();
  }

  @override
  bool shouldRepaint(RabbitPainter old) => old.pet != pet || old.mood != mood || old.t != t || old.showToy != showToy;
}

// ---------------------------------------------------------------------------
// 3. Bé Cáo Fennec — đuôi bông to đầu trắng đung đưa, đôi tai lớn tinh anh
// ---------------------------------------------------------------------------

class FoxPainter extends CustomPainter {
  FoxPainter(this.pet, this.mood, {this.t, this.showToy = false});
  final Pet pet;
  final CatMood mood;
  final double? t;
  final bool showToy;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    final coat = coatById(pet.coat);
    final base = Color(coat.base);
    final shade = Color(coat.shade);
    final belly = Color(coat.belly);
    final tipColor = Color(coat.patch ?? 0xFF5B4A5E);
    final stage = pet.stage.clamp(0, 2);
    final grow = const [0.82, 0.91, 1.0][stage];
    const ground = 90.0;
    canvas.translate(50, 92);
    canvas.scale(grow);
    canvas.translate(-50, -92);

    final phase = (t ?? 0) * 2 * math.pi;
    final breathe = t == null ? 0.0 : math.sin(phase) * 0.65;
    final tailSway = t == null ? 0.0 : math.sin(phase) * 0.16;
    final hop = t != null && (mood == CatMood.play || mood == CatMood.celebrate) ? -math.sin(phase * 2).abs() * 3.0 : 0.0;
    final blink = t != null && (t! % 0.5) > 0.47;

    final headR = const [20.5, 19.2, 18.2][stage];
    final bodyW = const [30.0, 35.5, 41.0][stage];
    final bodyH = const [21.5, 26.5, 30.5][stage] + breathe;
    final bodyTop = ground - bodyH + hop;
    var head = Offset(50, bodyTop - headR * 0.42);
    if (mood == CatMood.eat) head = head.translate(0, 3.5);
    if (mood == CatMood.sleep) head = head.translate(0, 2);

    final stroke = _stroke();
    final fill = Paint()..style = PaintingStyle.fill;

    _softShadow(canvas, const Offset(50, ground + 2), bodyW + 26, 8);

    // Đuôi cáo xù to, đầu đuôi màu kem trắng, đung đưa mềm mại.
    canvas.save();
    canvas.translate(50 + bodyW * .34, ground - 7 + hop);
    canvas.rotate(tailSway);
    final tail = Path()
      ..moveTo(0, 2)
      ..cubicTo(18, 4, 28, -12, 22, -26)
      ..cubicTo(15, -24, 6, -12, 0, -4)
      ..close();
    canvas.drawPath(
      tail,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [shade, base, base],
        ).createShader(const Rect.fromLTWH(0, -26, 28, 30)),
    );
    canvas.save();
    canvas.clipPath(tail);
    canvas.drawCircle(const Offset(22, -22), 9.5, fill..color = belly);
    canvas.restore();
    canvas.drawPath(tail, stroke);
    canvas.restore();

    // Thân cáo.
    final body = Path()
      ..moveTo(50 - bodyW / 2, ground + hop)
      ..cubicTo(50 - bodyW / 2 - 2, ground - bodyH * .55 + hop, 50 - bodyW * .3, bodyTop, 50, bodyTop)
      ..cubicTo(50 + bodyW * .3, bodyTop, 50 + bodyW / 2 + 2, ground - bodyH * .55 + hop, 50 + bodyW / 2, ground + hop)
      ..close();
    final bodyRect = Rect.fromLTRB(50 - bodyW / 2 - 2, bodyTop, 50 + bodyW / 2 + 2, ground + hop);
    canvas.drawPath(
      body,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 1.05,
          colors: [Color.lerp(base, Colors.white, .25)!, base, shade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(bodyRect),
    );
    canvas.save();
    canvas.clipPath(body);
    canvas.drawOval(Rect.fromCenter(center: Offset(50, ground - bodyH * .38 + hop), width: bodyW * .5, height: bodyH * .82), fill..color = belly);
    canvas.restore();
    canvas.drawPath(body, stroke);

    // Chân trước nhỏ mang tất sẫm.
    final pawY = ground - 3 + hop;
    for (final dx in [-7.0, 7.0]) {
      final raised = (mood == CatMood.play && dx > 0) || mood == CatMood.celebrate;
      final c = raised ? Offset(50 + dx * 1.6, pawY - bodyH * .52) : Offset(50 + dx, pawY);
      final r = Rect.fromCenter(center: c, width: 8.8, height: 6.8);
      canvas.drawOval(r, fill..color = tipColor);
      canvas.drawOval(r, stroke..strokeWidth = 1.9);
    }
    stroke.strokeWidth = 2.1;

    _neckAccessory(canvas, pet.accessory, head, headR, stroke);

    // Đôi tai cáo Fennec lớn, đầu tai sẫm, lòng tai kem đào.
    for (final side in [-1.0, 1.0]) {
      final droop = mood == CatMood.sleep ? 0.16 : 0.0;
      final a = -math.pi / 2 + side * (0.66 + droop);
      final tip = head + Offset(math.cos(a), math.sin(a)) * (headR + 14.5);
      final b1 = head + Offset(math.cos(a - .44), math.sin(a - .44)) * (headR - 2);
      final b2 = head + Offset(math.cos(a + .44), math.sin(a + .44)) * (headR - 2);
      final ear = Path()
        ..moveTo(b1.dx, b1.dy)
        ..quadraticBezierTo(tip.dx - side * 2, tip.dy + 1, tip.dx, tip.dy)
        ..quadraticBezierTo(tip.dx + side * 2, tip.dy + 2, b2.dx, b2.dy)
        ..close();
      canvas.drawPath(ear, fill..color = base);
      canvas.save();
      canvas.clipPath(ear);
      canvas.drawCircle(tip, 6.2, fill..color = tipColor);
      canvas.restore();
      final inner = Path()
        ..moveTo(b1.dx + (tip.dx - b1.dx) * .22, b1.dy + (tip.dy - b1.dy) * .22 + 2)
        ..lineTo(tip.dx + (head.dx - tip.dx) * .3, tip.dy + (head.dy - tip.dy) * .3)
        ..lineTo(b2.dx + (tip.dx - b2.dx) * .22, b2.dy + (tip.dy - b2.dy) * .22 + 2)
        ..close();
      canvas.drawPath(inner, fill..color = belly);
      canvas.drawPath(ear, stroke);
    }

    // Đầu cáo hơi bầu với chỏm má kem đặc trưng.
    final headRect = Rect.fromCenter(center: head, width: headR * 2.32, height: headR * 1.88);
    canvas.drawOval(
      headRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.32, -0.45),
          radius: 1.08,
          colors: [Color.lerp(base, Colors.white, .28)!, base, shade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(headRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(headRect));
    // Mảng má kem hai bên.
    canvas.drawOval(Rect.fromCenter(center: head.translate(-headR * .65, headR * .52), width: headR * 1.35, height: headR * .9), fill..color = belly);
    canvas.drawOval(Rect.fromCenter(center: head.translate(headR * .65, headR * .52), width: headR * 1.35, height: headR * .9), fill..color = belly);
    canvas.save();
    canvas.translate(head.dx - headR * .36, head.dy - headR * .52);
    canvas.rotate(-0.38);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: headR * .45, height: headR * .19), Paint()..color = Colors.white.withValues(alpha: .42));
    canvas.restore();
    canvas.restore();
    canvas.drawOval(headRect, stroke);

    // Má hồng tán mềm.
    _blush(canvas, head.translate(-headR * .62, headR * .34));
    _blush(canvas, head.translate(headR * .62, headR * .34));

    // Mắt long lanh.
    final eyeL = head.translate(-headR * .42, headR * .02);
    final eyeR = head.translate(headR * .42, headR * .02);
    final eyeR0 = const [3.9, 3.6, 3.4][stage];
    switch (mood) {
      case CatMood.happy || CatMood.celebrate || CatMood.eat:
        _arcEye(canvas, eyeL, stroke, up: true);
        _arcEye(canvas, eyeR, stroke, up: true);
      case CatMood.sleep:
        _arcEye(canvas, eyeL.translate(0, 1), stroke, up: false);
        _arcEye(canvas, eyeR.translate(0, 1), stroke, up: false);
      case CatMood.focus:
        canvas.drawOval(Rect.fromCenter(center: eyeL.translate(0, 2), width: eyeR0 * 1.8, height: eyeR0 * 1.2), fill..color = _outline);
        canvas.drawOval(Rect.fromCenter(center: eyeR.translate(0, 2), width: eyeR0 * 1.8, height: eyeR0 * 1.2), fill..color = _outline);
      default:
        if (blink) {
          canvas.drawLine(eyeL.translate(-3, 0), eyeL.translate(3, 0), stroke);
          canvas.drawLine(eyeR.translate(-3, 0), eyeR.translate(3, 0), stroke);
        } else {
          _jewelEye(canvas, eyeL, eyeR0, tint: const Color(0xFFFFB74D));
          _jewelEye(canvas, eyeR, eyeR0, tint: const Color(0xFFFFB74D));
        }
    }

    // Mũi bóng & miệng tinh nghịch.
    final nose = head.translate(0, headR * .3);
    canvas.drawOval(Rect.fromCenter(center: nose, width: 4.8, height: 3.3), Paint()..color = _outline);
    canvas.drawCircle(nose.translate(-0.8, -0.6), 0.65, Paint()..color = Colors.white.withValues(alpha: .78));
    final m = _stroke(1.7);
    if (mood == CatMood.happy || mood == CatMood.celebrate) {
      final mouth = Path()
        ..moveTo(nose.dx - 3.4, nose.dy + 2.4)
        ..quadraticBezierTo(nose.dx, nose.dy + 8.0, nose.dx + 3.4, nose.dy + 2.4)
        ..close();
      canvas.drawPath(mouth, Paint()..color = const Color(0xFFE38C9E));
      canvas.drawPath(mouth, m);
    } else if (mood == CatMood.sleep) {
      canvas.drawLine(nose.translate(-1.5, 3.0), nose.translate(1.5, 3.0), m);
    } else {
      canvas.drawArc(Rect.fromCenter(center: nose.translate(-2.0, 2.6), width: 4.0, height: 3.4), 0, math.pi, false, m);
      canvas.drawArc(Rect.fromCenter(center: nose.translate(2.0, 2.6), width: 4.0, height: 3.4), 0, math.pi, false, m);
    }

    _headAccessory(canvas, pet.accessory, head, headR, stroke);

    switch (mood) {
      case CatMood.focus:
        _book(canvas, Offset(50, ground - 9), stroke);
      case CatMood.eat:
        _bowl(canvas, Offset(50, ground - 1), stroke);
      case CatMood.sleep:
        _zz(canvas, head.translate(headR + 5, -headR - 2));
      case CatMood.celebrate:
        _sparkle(canvas, const Offset(15, 28), 4.5);
        _sparkle(canvas, const Offset(86, 24), 4);
      case CatMood.happy:
        _heart(canvas, head.translate(headR + 5, -headR - 3), 4.5);
      default:
        break;
    }
    _drawToy(canvas, pet, mood, bodyW, ground, t, phase, showToy);
    canvas.restore();
  }

  @override
  bool shouldRepaint(FoxPainter old) => old.pet != pet || old.mood != mood || old.t != t || old.showToy != showToy;
}
