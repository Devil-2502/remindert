import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/companion_models.dart';
import 'companion.dart' show MamColors;
import 'panda.dart';
import 'pet_visual.dart';
import 'pets_extra.dart';
import 'theme.dart';

/// Trạng thái biểu cảm (chung cho mèo và gấu trúc).
enum CatMood {
  idle, // Chờ, thư giãn.
  happy, // Vui (sau khi vuốt ve).
  focus, // Đang tập trung: đọc sách.
  sleep, // Nghỉ hoặc ngủ.
  play, // Chơi cùng đồ chơi.
  eat, // Ăn món thưởng.
  celebrate, // Chúc mừng.
}

String catMoodLabel(CatMood m) => switch (m) {
      CatMood.idle => 'đang thư giãn',
      CatMood.happy => 'đang vui',
      CatMood.focus => 'đang đọc sách cùng bạn',
      CatMood.sleep => 'đang ngủ',
      CatMood.play => 'đang chơi',
      CatMood.eat => 'đang ăn',
      CatMood.celebrate => 'đang chúc mừng',
    };

/// Bé mèo vẽ bằng vector, cùng nét viền, bảng màu và tỷ lệ với Bạn Mầm.
///
/// Khi [animate] và người dùng không tắt hiệu ứng / không bật giảm chuyển
/// động: thở nhẹ, đuôi đung đưa, chớp mắt — một bộ điều khiển duy nhất, tự
/// dừng khi màn hình không hiển thị (TickerMode). Ngược lại là hình tĩnh.
class CatView extends StatefulWidget {
  const CatView({
    super.key,
    required this.pet,
    this.mood = CatMood.idle,
    this.size = 120,
    this.animate = true,
    this.showToy = false,
    this.semanticLabel,
    this.tiltX = 0,
    this.tiltY = 0,
    this.isPetting = false,
    this.tapTick = 0,
    this.pokeX = 0.5,
    this.pokeY = 0.5,
    this.pokeStrength = 0,
    this.blush = false,
  });
  final Pet pet;
  final CatMood mood;
  final double size;
  final bool animate;
  final bool showToy;
  final String? semanticLabel;
  final double tiltX;
  final double tiltY;
  final bool isPetting;
  final int tapTick;
  final double pokeX;
  final double pokeY;
  final double pokeStrength;
  final bool blush;

  @override
  State<CatView> createState() => _CatViewState();
}

class _CatViewState extends State<CatView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  Set<String>? _riveAssets = RiveAssetRegistry.cached;

  @override
  void initState() {
    super.initState();
    if (_riveAssets == null) {
      RiveAssetRegistry.load().then((set) {
        if (mounted && set.isNotEmpty) setState(() => _riveAssets = set);
      });
    }
  }

  void _sync(bool on) {
    if (on && !_c.isAnimating) {
      _c.repeat();
    } else if (!on && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final moving = widget.animate && context.effectsOn;
    _sync(moving);
    final label = widget.semanticLabel ?? '${widget.pet.name}, ${widget.pet.stageName.toLowerCase()}, ${catMoodLabel(widget.mood)}';
    final plush = plushAssetFor(widget.pet.species, widget.mood);
    final rivePath = RiveAssetRegistry.pathFor(widget.pet.species);
    final hasRive = _riveAssets?.contains(rivePath) ?? false;

    Widget buildVector(double? t) => CustomPaint(
          painter: petPainter(widget.pet, widget.mood, t: t, showToy: widget.showToy),
        );

    Widget buildBody(double phase) {
      final vecFallback = buildVector(moving ? phase : null);
      final plushOrVector = plush != null
          ? PlushPetView(
              pet: widget.pet,
              assetPath: plush,
              mood: widget.mood,
              size: widget.size,
              phase: phase,
              moving: moving,
              tiltX: widget.tiltX,
              tiltY: widget.tiltY,
              isPetting: widget.isPetting,
              tapTick: widget.tapTick,
              pokeX: widget.pokeX,
              pokeY: widget.pokeY,
              pokeStrength: widget.pokeStrength,
              blush: widget.blush,
              fallback: vecFallback,
            )
          : vecFallback;
      if (hasRive) {
        return RivePetView(
          assetPath: rivePath,
          mood: widget.mood,
          size: widget.size,
          isPetting: widget.isPetting,
          lookX: widget.tiltX,
          lookY: widget.tiltY,
          tapTick: widget.tapTick,
          fallback: plushOrVector,
        );
      }
      return plushOrVector;
    }

    return Semantics(
      label: label,
      image: true,
      child: SizedBox.square(
        dimension: widget.size,
        child: RepaintBoundary(
          child: moving
              ? AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) => buildBody(_c.value),
                )
              : buildBody(0),
        ),
      ),
    );
  }
}

/// Hoạ sĩ đúng loài (gấu trúc, mèo, cún, thỏ, cáo).
CustomPainter petPainter(Pet pet, CatMood mood, {double? t, bool showToy = false}) => switch (pet.species) {
      'panda' => PandaPainter(pet, mood, t: t, showToy: showToy),
      'dog' => DogPainter(pet, mood, t: t, showToy: showToy),
      'rabbit' => RabbitPainter(pet, mood, t: t, showToy: showToy),
      'fox' => FoxPainter(pet, mood, t: t, showToy: showToy),
      _ => CatPainter(pet, mood, t: t, showToy: showToy),
    };

/// Vẽ bé mèo trên lưới 100 × 100. [t] (0…1) là pha chuyển động; null = tĩnh.
class CatPainter extends CustomPainter {
  CatPainter(this.pet, this.mood, {this.t, this.showToy = false});
  final Pet pet;
  final CatMood mood;
  final double? t;
  final bool showToy;

  static const _outline = MamColors.outline;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);
    final coat = coatById(pet.coat);
    final base = Color(coat.base);
    final shade = Color(coat.shade);
    final belly = Color(coat.belly);
    final patch = coat.patch == null ? null : Color(coat.patch!);
    final stage = pet.stage.clamp(0, 2);
    // Mèo con nhỏ hơn, trưởng thành to nhất (neo ở mặt sàn).
    final grow = const [0.8, 0.9, 1.0][stage];
    canvas.translate(50, 92);
    canvas.scale(grow);
    canvas.translate(-50, -92);
    final phase = (t ?? 0) * 2 * math.pi;
    final breathe = t == null ? 0.0 : math.sin(phase) * 0.6;
    final sway = t == null ? 0.0 : math.sin(phase) * 0.18;
    final blink = t != null && (t! % 0.5) > 0.47; // Chớp mắt hai lần mỗi vòng.

    // Tỷ lệ theo giai đoạn: mèo con đầu to thân nhỏ, trưởng thành thân dài hơn.
    final headR = const [21.0, 19.5, 18.5][stage];
    final bodyW = const [30.0, 36.0, 42.0][stage];
    final bodyH = const [21.0, 27.0, 31.0][stage] + breathe;
    final tailLen = const [16.0, 22.0, 28.0][stage];
    const ground = 90.0;
    final bodyTop = ground - bodyH;
    var head = Offset(50, bodyTop - headR * 0.45);
    if (mood == CatMood.eat) head = head.translate(0, 4);
    if (mood == CatMood.sleep) head = head.translate(0, 2);

    final stroke = Paint()
      ..color = _outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..style = PaintingStyle.fill;

    // Bóng đổ mềm.
    final shadowRect = Rect.fromCenter(center: const Offset(50, ground + 2), width: bodyW + 26, height: 8);
    canvas.drawOval(
      shadowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [_outline.withValues(alpha: .16), _outline.withValues(alpha: 0)],
        ).createShader(shadowRect),
    );

    // Đuôi (sau thân), đung đưa.
    canvas.save();
    canvas.translate(50 + bodyW * .38, ground - 5);
    canvas.rotate(sway);
    final tail = Path()
      ..moveTo(0, 0)
      ..cubicTo(tailLen * .7, 2, tailLen * .9, -tailLen * .5, tailLen * .55, -tailLen * .95);
    canvas.drawPath(tail, Paint()
      ..color = _outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9.4
      ..strokeCap = StrokeCap.round);
    canvas.drawPath(tail, Paint()
      ..color = patch ?? base
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.2
      ..strokeCap = StrokeCap.round);
    canvas.restore();

    // Thân đổ khối mềm.
    final body = Path()
      ..moveTo(50 - bodyW / 2, ground)
      ..cubicTo(50 - bodyW / 2 - 2, ground - bodyH * .55, 50 - bodyW * .3, bodyTop, 50, bodyTop)
      ..cubicTo(50 + bodyW * .3, bodyTop, 50 + bodyW / 2 + 2, ground - bodyH * .55, 50 + bodyW / 2, ground)
      ..close();
    final bodyBounds = Rect.fromLTRB(50 - bodyW / 2 - 2, bodyTop, 50 + bodyW / 2 + 2, ground);
    canvas.drawPath(
      body,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 1.05,
          colors: [Color.lerp(base, Colors.white, .25)!, base, shade],
          stops: const [0.0, 0.62, 1.0],
        ).createShader(bodyBounds),
    );
    canvas.save();
    canvas.clipPath(body);
    if (patch != null && pet.coat == 'tam') {
      canvas.drawCircle(Offset(50 + bodyW * .38, ground - bodyH * .55), bodyW * .3, fill..color = patch);
      canvas.drawCircle(Offset(50 - bodyW * .42, ground - 2), bodyW * .2, fill..color = const Color(0xFF6B5B57));
    }
    if (patch != null && pet.coat == 'cam') {
      for (var i = 0; i < 3; i++) {
        final x = 50 - bodyW * .46 + i * 3.5;
        canvas.drawLine(Offset(x, ground - bodyH * .75 + i * 4), Offset(x + 5, ground - bodyH * .65 + i * 4),
            Paint()
              ..color = patch
              ..strokeWidth = 2.4
              ..strokeCap = StrokeCap.round);
      }
    }
    // Bụng sáng.
    canvas.drawOval(Rect.fromCenter(center: Offset(50, ground - bodyH * .38), width: bodyW * .5, height: bodyH * .8),
        fill..color = belly);
    canvas.restore();
    canvas.drawPath(body, stroke);

    // Chân trước.
    final pawY = ground - 3;
    for (final dx in [-7.0, 7.0]) {
      final raised = mood == CatMood.play && dx > 0 || mood == CatMood.celebrate;
      final c = raised ? Offset(50 + dx * 1.6, pawY - bodyH * .55) : Offset(50 + dx, pawY);
      final r = Rect.fromCenter(center: c, width: 9, height: 7);
      canvas.drawOval(r, fill..color = belly);
      canvas.drawOval(r, stroke..strokeWidth = 2);
    }
    stroke.strokeWidth = 2.4;

    // Phụ kiện ở cổ (vẽ trước đầu).
    _neckAccessory(canvas, head, headR, stroke);

    // Tai.
    for (final side in [-1.0, 1.0]) {
      final droop = mood == CatMood.sleep ? 0.12 : 0.0;
      final a = -math.pi / 2 + side * (0.62 + droop);
      final tip = head + Offset(math.cos(a), math.sin(a)) * (headR + 9);
      final b1 = head + Offset(math.cos(a - .48), math.sin(a - .48)) * (headR - 1);
      final b2 = head + Offset(math.cos(a + .48), math.sin(a + .48)) * (headR - 1);
      final ear = Path()
        ..moveTo(b1.dx, b1.dy)
        ..quadraticBezierTo(tip.dx - side * 1.5, tip.dy + 1, tip.dx, tip.dy)
        ..quadraticBezierTo(tip.dx + side * 1.5, tip.dy + 2, b2.dx, b2.dy)
        ..close();
      canvas.drawPath(ear, fill..color = (pet.coat == 'tam' && side < 0) ? const Color(0xFF6B5B57) : base);
      canvas.drawPath(ear, stroke);
      final inner = Path()
        ..moveTo(b1.dx + (tip.dx - b1.dx) * .25, b1.dy + (tip.dy - b1.dy) * .25 + 2)
        ..lineTo(tip.dx + (head.dx - tip.dx) * .25, tip.dy + (head.dy - tip.dy) * .25)
        ..lineTo(b2.dx + (tip.dx - b2.dx) * .25, b2.dy + (tip.dy - b2.dy) * .25 + 2)
        ..close();
      canvas.drawPath(inner, fill..color = MamColors.cheek.withValues(alpha: .8));
    }

    // Đầu: tròn hơi bè ngang, đổ khối mềm + vệt sáng trên trán.
    final headRect = Rect.fromCenter(center: head, width: headR * 2.2, height: headR * 1.9);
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
    if (pet.coat == 'muc') {
      // Mõm trắng của mèo tuxedo.
      canvas.drawOval(Rect.fromCenter(center: head.translate(0, headR * .55), width: headR * 1.3, height: headR * .95),
          fill..color = belly);
    }
    if (pet.coat == 'tam' && patch != null) {
      canvas.drawCircle(head.translate(headR * .9, -headR * .6), headR * .7, fill..color = patch);
      canvas.drawCircle(head.translate(-headR * 1.0, -headR * .7), headR * .55, fill..color = const Color(0xFF6B5B57));
    }
    if (pet.coat == 'cam' && patch != null) {
      for (final dx in [-5.0, 0.0, 5.0]) {
        canvas.drawLine(head.translate(dx * .9, -headR * .95), head.translate(dx * .7, -headR * .62), Paint()
          ..color = patch
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round);
      }
    }
    canvas.drawOval(Rect.fromCenter(center: head.translate(0, headR * .9), width: headR * 2.4, height: headR * .7),
        fill..color = shade.withValues(alpha: .42));
    canvas.save();
    canvas.translate(head.dx - headR * .38, head.dy - headR * .55);
    canvas.rotate(-0.38);
    canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: headR * .48, height: headR * .2),
        Paint()..color = Colors.white.withValues(alpha: pet.coat == 'muc' ? .22 : .42));
    canvas.restore();
    canvas.restore();
    canvas.drawOval(headRect, stroke);

    // Má hồng tán mềm.
    for (final cx in [head.dx - headR * .6, head.dx + headR * .6]) {
      final r = Rect.fromCenter(center: Offset(cx, head.dy + headR * .35), width: 10.5, height: 6.5);
      canvas.drawOval(
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [MamColors.cheek.withValues(alpha: .85), MamColors.cheek.withValues(alpha: 0)],
          ).createShader(r),
      );
    }

    // Mắt long lanh có chiều sâu.
    final eyeL = head.translate(-headR * .42, headR * .02);
    final eyeR = head.translate(headR * .42, headR * .02);
    final eyeR0 = const [4.0, 3.7, 3.5][stage];
    fill.color = _outline;
    switch (mood) {
      case CatMood.happy || CatMood.celebrate || CatMood.eat:
        _arc(canvas, eyeL, stroke, up: true);
        _arc(canvas, eyeR, stroke, up: true);
      case CatMood.sleep:
        _arc(canvas, eyeL.translate(0, 1), stroke, up: false);
        _arc(canvas, eyeR.translate(0, 1), stroke, up: false);
      case CatMood.focus:
        // Nhìn xuống cuốn sách.
        canvas.drawOval(Rect.fromCenter(center: eyeL.translate(0, 2), width: eyeR0 * 1.9, height: eyeR0 * 1.3), fill);
        canvas.drawOval(Rect.fromCenter(center: eyeR.translate(0, 2), width: eyeR0 * 1.9, height: eyeR0 * 1.3), fill);
      default:
        if (blink) {
          canvas.drawLine(eyeL.translate(-3, 0), eyeL.translate(3, 0), stroke);
          canvas.drawLine(eyeR.translate(-3, 0), eyeR.translate(3, 0), stroke);
        } else {
          for (final c in [eyeL, eyeR]) {
            canvas.drawCircle(c, eyeR0, fill..color = _outline);
            canvas.drawArc(
              Rect.fromCircle(center: c, radius: eyeR0 * .72),
              0.35,
              math.pi - 0.7,
              false,
              Paint()
                ..color = const Color(0xFFA48EFF).withValues(alpha: .65)
                ..style = PaintingStyle.stroke
                ..strokeWidth = eyeR0 * .26
                ..strokeCap = StrokeCap.round,
            );
            canvas.drawCircle(c.translate(-eyeR0 * .3, -eyeR0 * .3), eyeR0 * .38, Paint()..color = Colors.white);
            canvas.drawCircle(c.translate(eyeR0 * .3, eyeR0 * .26), eyeR0 * .18, Paint()..color = Colors.white.withValues(alpha: .9));
          }
        }
    }

    // Mũi bóng và miệng.
    final nose = head.translate(0, headR * .3);
    final noseP = Path()
      ..moveTo(nose.dx - 2.3, nose.dy - 1.2)
      ..lineTo(nose.dx + 2.3, nose.dy - 1.2)
      ..lineTo(nose.dx, nose.dy + 1.3)
      ..close();
    canvas.drawPath(noseP, Paint()..color = const Color(0xFFE07B9A));
    canvas.drawCircle(nose.translate(-0.6, -0.5), 0.55, Paint()..color = Colors.white.withValues(alpha: .75));
    final m = Paint()
      ..color = _outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    if (mood == CatMood.celebrate || mood == CatMood.happy) {
      final mouth = Path()
        ..moveTo(nose.dx - 3.5, nose.dy + 2.5)
        ..quadraticBezierTo(nose.dx, nose.dy + 8, nose.dx + 3.5, nose.dy + 2.5)
        ..close();
      canvas.drawPath(mouth, Paint()..color = const Color(0xFFB4475F));
      canvas.drawPath(mouth, m);
    } else if (mood == CatMood.sleep) {
      canvas.drawLine(nose.translate(-1.5, 3.2), nose.translate(1.5, 3.2), m);
    } else {
      canvas.drawArc(Rect.fromCenter(center: nose.translate(-2, 2.6), width: 4, height: 3.6), 0, math.pi, false, m);
      canvas.drawArc(Rect.fromCenter(center: nose.translate(2, 2.6), width: 4, height: 3.6), 0, math.pi, false, m);
    }
    // Ria.
    final w = Paint()
      ..color = _outline.withValues(alpha: .55)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (final side in [-1.0, 1.0]) {
      for (final dy in [-1.5, 1.5]) {
        canvas.drawLine(head.translate(side * headR * .72, headR * .3 + dy), head.translate(side * (headR * 1.18), headR * .22 + dy * 2), w);
      }
    }

    // Phụ kiện trên đầu.
    _headAccessory(canvas, head, headR, stroke);

    // Đạo cụ theo trạng thái.
    switch (mood) {
      case CatMood.focus:
        _book(canvas, Offset(50, ground - 9), stroke);
      case CatMood.eat:
        _bowl(canvas, Offset(50, ground - 1), stroke);
      case CatMood.sleep:
        _zz(canvas, head.translate(headR + 6, -headR - 2));
      case CatMood.celebrate:
        _sparkle(canvas, const Offset(16, 30), 4.5);
        _sparkle(canvas, const Offset(86, 26), 4);
        _sparkle(canvas, const Offset(78, 10), 2.4);
      case CatMood.happy:
        _heart(canvas, head.translate(headR + 6, -headR - 4), 4.5);
      default:
        break;
    }
    if (mood == CatMood.play || showToy) {
      final toyAt = mood == CatMood.play ? Offset(50 + bodyW / 2 + 10, ground - 8 - (t == null ? 0 : math.sin(phase * 2).abs() * 4)) : Offset(50 - bodyW / 2 - 10, ground - 5);
      paintItemArt(canvas, itemById(pet.toy) ?? shopItems.firstWhere((i) => i.id == 'toy_yarn'), toyAt, 14);
    }
    canvas.restore();
  }

  void _neckAccessory(Canvas canvas, Offset head, double headR, Paint stroke) {
    final neck = head.translate(0, headR * .92);
    switch (pet.accessory) {
      case 'acc_bell':
        final band = RRect.fromRectAndRadius(Rect.fromCenter(center: neck, width: headR * 1.6, height: 4.4), const Radius.circular(2.2));
        canvas.drawRRect(band, Paint()..color = const Color(0xFF7C6FE6));
        canvas.drawRRect(band, stroke..strokeWidth = 1.8);
        canvas.drawCircle(neck.translate(0, 4.2), 3.4, Paint()..color = const Color(0xFFFFD66B));
        canvas.drawCircle(neck.translate(0, 4.2), 3.4, stroke);
        stroke.strokeWidth = 2.4;
      case 'acc_scarf':
        final band = RRect.fromRectAndRadius(Rect.fromCenter(center: neck, width: headR * 1.8, height: 6), const Radius.circular(3));
        final c = Paint()..color = const Color(0xFF6FD3B0);
        final tail = Path()
          ..moveTo(neck.dx + 5, neck.dy)
          ..lineTo(neck.dx + 10, neck.dy + 11)
          ..lineTo(neck.dx + 4, neck.dy + 12)
          ..lineTo(neck.dx + 1, neck.dy + 2)
          ..close();
        canvas.drawPath(tail, c);
        canvas.drawPath(tail, stroke..strokeWidth = 1.8);
        canvas.drawRRect(band, c);
        canvas.drawRRect(band, stroke);
        stroke.strokeWidth = 2.4;
    }
  }

  void _headAccessory(Canvas canvas, Offset head, double headR, Paint stroke) {
    switch (pet.accessory) {
      case 'acc_bow':
        final c = head.translate(headR * .62, -headR * .78);
        final pink = Paint()..color = const Color(0xFFF7A7BC);
        for (final side in [-1.0, 1.0]) {
          final wing = Path()
            ..moveTo(c.dx, c.dy)
            ..lineTo(c.dx + side * 7, c.dy - 4.5)
            ..lineTo(c.dx + side * 7, c.dy + 4.5)
            ..close();
          canvas.drawPath(wing, pink);
          canvas.drawPath(wing, stroke..strokeWidth = 1.8);
        }
        canvas.drawCircle(c, 2.4, Paint()..color = const Color(0xFFE07B9A));
        canvas.drawCircle(c, 2.4, stroke);
      case 'acc_beanie':
        final top = head.translate(0, -headR * .55);
        final cap = Path()
          ..moveTo(top.dx - headR * .95, top.dy + 3)
          ..quadraticBezierTo(top.dx, top.dy - headR * 1.15, top.dx + headR * .95, top.dy + 3)
          ..close();
        canvas.drawPath(cap, Paint()..color = const Color(0xFFB9A7FF));
        canvas.drawPath(cap, stroke..strokeWidth = 2);
        final rim = RRect.fromRectAndRadius(
            Rect.fromCenter(center: top.translate(0, 3), width: headR * 2.0, height: 5), const Radius.circular(2.5));
        canvas.drawRRect(rim, Paint()..color = const Color(0xFF8F7CE8));
        canvas.drawRRect(rim, stroke);
        canvas.drawCircle(top.translate(0, -headR * .62), 3.4, Paint()..color = Colors.white);
        canvas.drawCircle(top.translate(0, -headR * .62), 3.4, stroke);
      case 'acc_crown':
        for (var i = 0; i < 5; i++) {
          final a = -math.pi / 2 + (i - 2) * 0.38;
          final c = head + Offset(math.cos(a), math.sin(a)) * (headR * .95);
          final col = i.isEven ? const Color(0xFFFFB48A) : const Color(0xFFF7A7BC);
          canvas.drawCircle(c, 3.2, Paint()..color = col);
          canvas.drawCircle(c, 3.2, stroke..strokeWidth = 1.6);
          canvas.drawCircle(c, 1, Paint()..color = const Color(0xFFFFD66B));
        }
    }
    stroke.strokeWidth = 2.4;
  }

  void _arc(Canvas canvas, Offset c, Paint stroke, {required bool up}) {
    final r = Rect.fromCenter(center: c, width: 7.5, height: 6.5);
    canvas.drawArc(r, up ? math.pi + 0.35 : 0.35, math.pi - 0.7, false, stroke);
  }

  void _book(Canvas canvas, Offset c, Paint stroke) {
    final left = Path()
      ..moveTo(c.dx, c.dy + 2)
      ..quadraticBezierTo(c.dx - 7, c.dy - 2, c.dx - 14, c.dy)
      ..lineTo(c.dx - 13, c.dy + 10)
      ..quadraticBezierTo(c.dx - 7, c.dy + 8, c.dx, c.dy + 11)
      ..close();
    final right = Path()
      ..moveTo(c.dx, c.dy + 2)
      ..quadraticBezierTo(c.dx + 7, c.dy - 2, c.dx + 14, c.dy)
      ..lineTo(c.dx + 13, c.dy + 10)
      ..quadraticBezierTo(c.dx + 7, c.dy + 8, c.dx, c.dy + 11)
      ..close();
    final page = Paint()..color = Colors.white;
    canvas.drawPath(left, page);
    canvas.drawPath(right, page);
    canvas.drawPath(left, stroke..strokeWidth = 1.8);
    canvas.drawPath(right, stroke);
    final line = Paint()
      ..color = const Color(0xFFB9A7FF)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 2; i++) {
      canvas.drawLine(Offset(c.dx - 10, c.dy + 3.5 + i * 2.6), Offset(c.dx - 3, c.dy + 4 + i * 2.6), line);
      canvas.drawLine(Offset(c.dx + 3, c.dy + 4 + i * 2.6), Offset(c.dx + 10, c.dy + 3.5 + i * 2.6), line);
    }
    stroke.strokeWidth = 2.4;
  }

  void _bowl(Canvas canvas, Offset c, Paint stroke) {
    final bowl = Path()
      ..moveTo(c.dx - 12, c.dy - 7)
      ..lineTo(c.dx + 12, c.dy - 7)
      ..quadraticBezierTo(c.dx + 11, c.dy + 1, c.dx, c.dy + 1)
      ..quadraticBezierTo(c.dx - 11, c.dy + 1, c.dx - 12, c.dy - 7)
      ..close();
    canvas.drawOval(Rect.fromCenter(center: c.translate(0, -7.5), width: 18, height: 4), Paint()..color = const Color(0xFFFFC08A));
    canvas.drawPath(bowl, Paint()..color = const Color(0xFF7C6FE6));
    canvas.drawPath(bowl, stroke..strokeWidth = 2);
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
  bool shouldRepaint(CatPainter old) =>
      old.t != t ||
      old.mood != mood ||
      old.showToy != showToy ||
      old.pet.coat != pet.coat ||
      old.pet.stage != pet.stage ||
      old.pet.accessory != pet.accessory ||
      old.pet.toy != pet.toy;
}

// ---------------------------------------------------------------------------
// Vật phẩm và căn phòng
// ---------------------------------------------------------------------------

/// Hình một vật phẩm (dùng trong bộ sưu tập và trong phòng). Vẽ quanh tâm
/// [c], cạnh khoảng [r] × 2 trên lưới của canvas hiện tại.
void paintItemArt(Canvas canvas, ShopItem item, Offset c, double r) {
  final stroke = Paint()
    ..color = MamColors.outline
    ..style = PaintingStyle.stroke
    ..strokeWidth = r * .14
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  if (paintV5ItemArt(canvas, item, c, r, stroke)) return;
  final c1 = Paint()..color = Color(item.color);
  final c2 = Paint()..color = Color(item.color2);
  switch (item.id) {
    case 'acc_bow':
      for (final side in [-1.0, 1.0]) {
        final wing = Path()
          ..moveTo(c.dx, c.dy)
          ..lineTo(c.dx + side * r * .9, c.dy - r * .55)
          ..quadraticBezierTo(c.dx + side * r * 1.05, c.dy, c.dx + side * r * .9, c.dy + r * .55)
          ..close();
        canvas.drawPath(wing, c1);
        canvas.drawPath(wing, stroke);
      }
      canvas.drawCircle(c, r * .25, c2);
      canvas.drawCircle(c, r * .25, stroke);
    case 'acc_bell':
      canvas.drawArc(Rect.fromCircle(center: c.translate(0, -r * .35), radius: r * .7), .3, math.pi - .6, false,
          Paint()
            ..color = Color(item.color)
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * .3
            ..strokeCap = StrokeCap.round);
      canvas.drawCircle(c.translate(0, r * .45), r * .38, c2);
      canvas.drawCircle(c.translate(0, r * .45), r * .38, stroke);
      canvas.drawLine(c.translate(-r * .15, r * .55), c.translate(r * .15, r * .55), stroke);
    case 'acc_scarf':
      final band = RRect.fromRectAndRadius(Rect.fromCenter(center: c.translate(0, -r * .3), width: r * 1.8, height: r * .55), Radius.circular(r * .27));
      final tail = Path()
        ..moveTo(c.dx + r * .2, c.dy - r * .2)
        ..lineTo(c.dx + r * .75, c.dy + r * .9)
        ..lineTo(c.dx + r * .1, c.dy + r * .95)
        ..lineTo(c.dx - r * .15, c.dy - r * .1)
        ..close();
      canvas.drawPath(tail, c2);
      canvas.drawPath(tail, stroke);
      canvas.drawRRect(band, c1);
      canvas.drawRRect(band, stroke);
    case 'acc_beanie':
      final cap = Path()
        ..moveTo(c.dx - r * .9, c.dy + r * .35)
        ..quadraticBezierTo(c.dx, c.dy - r * 1.3, c.dx + r * .9, c.dy + r * .35)
        ..close();
      canvas.drawPath(cap, c1);
      canvas.drawPath(cap, stroke);
      final rim = RRect.fromRectAndRadius(Rect.fromCenter(center: c.translate(0, r * .45), width: r * 2, height: r * .42), Radius.circular(r * .2));
      canvas.drawRRect(rim, c2);
      canvas.drawRRect(rim, stroke);
      canvas.drawCircle(c.translate(0, -r * .75), r * .25, Paint()..color = Colors.white);
      canvas.drawCircle(c.translate(0, -r * .75), r * .25, stroke);
    case 'acc_crown':
      for (var i = 0; i < 5; i++) {
        final a = math.pi + (i * math.pi / 4);
        final p = c.translate(0, r * .45) + Offset(math.cos(a), math.sin(a)) * r * .8;
        canvas.drawCircle(p, r * .3, i.isEven ? c1 : Paint()..color = const Color(0xFFF7A7BC));
        canvas.drawCircle(p, r * .3, stroke);
      }
      canvas.drawArc(Rect.fromCircle(center: c.translate(0, r * .45), radius: r * .8), math.pi, math.pi, false, Paint()
        ..color = Color(item.color2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .12);
    case 'acc_dog_bone':
      canvas.drawArc(Rect.fromCircle(center: c.translate(0, -r * .3), radius: r * .7), .3, math.pi - .6, false,
          Paint()..color = Color(item.color)..style = PaintingStyle.stroke..strokeWidth = r * .28..strokeCap = StrokeCap.round);
      final bc = c.translate(0, r * .42);
      for (final dx in [-r * .38, r * .38]) {
        for (final dy in [-r * .14, r * .14]) {
          canvas.drawCircle(bc.translate(dx, dy), r * .18, c2);
          canvas.drawCircle(bc.translate(dx, dy), r * .18, stroke);
        }
      }
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: bc, width: r * .76, height: r * .28), Radius.circular(r * .12)), c2);
    case 'acc_dog_cap':
      final dome = Path()
        ..moveTo(c.dx - r * .85, c.dy + r * .35)
        ..quadraticBezierTo(c.dx - r * .1, c.dy - r * 1.1, c.dx + r * .65, c.dy + r * .35)
        ..close();
      canvas.drawPath(dome, c1);
      canvas.drawPath(dome, stroke);
      final visor = RRect.fromRectAndRadius(Rect.fromLTWH(c.dx - r * .15, c.dy + r * .15, r * 1.15, r * .32), Radius.circular(r * .15));
      canvas.drawRRect(visor, c2);
      canvas.drawRRect(visor, stroke);
    case 'acc_rabbit_headphones':
      canvas.drawArc(Rect.fromCircle(center: c.translate(0, r * .1), radius: r * .82), math.pi, math.pi, false,
          Paint()..color = Color(item.color)..style = PaintingStyle.stroke..strokeWidth = r * .22..strokeCap = StrokeCap.round);
      for (final s in [-1.0, 1.0]) {
        final cup = RRect.fromRectAndRadius(Rect.fromCenter(center: c.translate(s * r * .78, r * .25), width: r * .42, height: r * .75), Radius.circular(r * .2));
        canvas.drawRRect(cup, c2);
        canvas.drawRRect(cup, stroke);
      }
    case 'acc_rabbit_carrot':
      final car = Path()
        ..moveTo(c.dx - r * .65, c.dy + r * .55)
        ..lineTo(c.dx + r * .25, c.dy - r * .45)
        ..lineTo(c.dx + r * .55, c.dy + r * .05)
        ..close();
      canvas.drawPath(car, c1);
      canvas.drawPath(car, stroke);
      canvas.drawLine(c.translate(r * .38, -r * .22), c.translate(r * .8, -r * .65),
          Paint()..color = Color(item.color2)..strokeWidth = r * .2..strokeCap = StrokeCap.round);
    case 'acc_fox_scarf':
      final band = RRect.fromRectAndRadius(Rect.fromCenter(center: c.translate(0, -r * .25), width: r * 1.8, height: r * .55), Radius.circular(r * .26));
      final tail = RRect.fromRectAndRadius(Rect.fromLTWH(c.dx + r * .15, c.dy - r * .1, r * .55, r * 1.0), Radius.circular(r * .22));
      canvas.drawRRect(tail, c1);
      canvas.drawLine(c.translate(r * .2, r * .55), c.translate(r * .65, r * .55), Paint()..color = Color(item.color2)..strokeWidth = r * .18);
      canvas.drawRRect(tail, stroke);
      canvas.drawRRect(band, c1);
      canvas.drawRRect(band, stroke);
    case 'acc_fox_glasses':
      final lens = Paint()..color = Color(item.color2).withValues(alpha: .35);
      for (final s in [-1.0, 1.0]) {
        canvas.drawCircle(c.translate(s * r * .5, 0), r * .42, lens);
        canvas.drawCircle(c.translate(s * r * .5, 0), r * .42, stroke);
      }
      canvas.drawLine(c.translate(-r * .08, 0), c.translate(r * .08, 0), stroke);
    case 'acc_capy_yuzu':
      canvas.drawCircle(c.translate(0, r * .12), r * .62, c1);
      canvas.drawCircle(c.translate(0, r * .12), r * .62, stroke);
      final leaf = Path()
        ..moveTo(c.dx, c.dy - r * .5)
        ..quadraticBezierTo(c.dx + r * .55, c.dy - r * .95, c.dx + r * .65, c.dy - r * .35)
        ..quadraticBezierTo(c.dx + r * .25, c.dy - r * .35, c.dx, c.dy - r * .5)
        ..close();
      canvas.drawPath(leaf, c2);
      canvas.drawPath(leaf, stroke);
    case 'acc_otter_shell':
      final sh = Path()
        ..moveTo(c.dx, c.dy + r * .62)
        ..lineTo(c.dx - r * .72, c.dy - r * .22)
        ..quadraticBezierTo(c.dx, c.dy - r * .88, c.dx + r * .72, c.dy - r * .22)
        ..close();
      canvas.drawPath(sh, c1);
      canvas.drawPath(sh, stroke);
      canvas.drawCircle(c, r * .18, c2);
    case 'acc_owl_hat':
      final top = Path()
        ..moveTo(c.dx, c.dy - r * .62)
        ..lineTo(c.dx + r * .88, c.dy - r * .15)
        ..lineTo(c.dx, c.dy + r * .30)
        ..lineTo(c.dx - r * .88, c.dy - r * .15)
        ..close();
      canvas.drawPath(top, c1);
      canvas.drawPath(top, stroke);
      canvas.drawLine(c.translate(r * .65, -r * .05), c.translate(r * .72, r * .62), Paint()..color = Color(item.color2)..strokeWidth = r * .14..strokeCap = StrokeCap.round);
    case 'toy_yarn':
      canvas.drawCircle(c, r * .75, c1);
      final l = Paint()
        ..color = Color(item.color2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .1
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(Rect.fromCircle(center: c.translate(-r * .3, 0), radius: r * .55), -1, 2, false, l);
      canvas.drawArc(Rect.fromCircle(center: c.translate(r * .2, r * .2), radius: r * .5), 2, 2, false, l);
      canvas.drawCircle(c, r * .75, stroke);
      canvas.drawPath(
          Path()
            ..moveTo(c.dx + r * .6, c.dy + r * .45)
            ..quadraticBezierTo(c.dx + r * 1.1, c.dy + r * .9, c.dx + r * .7, c.dy + r * 1.0),
          stroke);
    case 'toy_mouse':
      final body = Path()
        ..moveTo(c.dx - r * .85, c.dy + r * .35)
        ..quadraticBezierTo(c.dx - r * .6, c.dy - r * .6, c.dx + r * .25, c.dy - r * .3)
        ..quadraticBezierTo(c.dx + r * .8, c.dy - r * .05, c.dx + r * .75, c.dy + r * .35)
        ..close();
      canvas.drawPath(body, c1);
      canvas.drawPath(body, stroke);
      canvas.drawCircle(c.translate(r * .05, -r * .4), r * .22, c2);
      canvas.drawCircle(c.translate(r * .05, -r * .4), r * .22, stroke);
      canvas.drawCircle(c.translate(r * .45, -r * .05), r * .07, Paint()..color = MamColors.outline);
      canvas.drawPath(
          Path()
            ..moveTo(c.dx - r * .85, c.dy + r * .3)
            ..quadraticBezierTo(c.dx - r * 1.2, c.dy, c.dx - r * 1.0, c.dy - r * .4),
          stroke);
    case 'toy_feather':
      canvas.drawLine(c.translate(-r * .9, r * .9), c.translate(r * .1, -r * .1), stroke..strokeWidth = r * .12);
      for (final (dx, dy, col) in [(.15, -.35, c1), (.45, -.1, c2), (.3, -.6, Paint()..color = const Color(0xFFB9A7FF))]) {
        final p = c.translate(dx * r, dy * r);
        final f = Path()
          ..moveTo(p.dx - r * .15, p.dy + r * .15)
          ..quadraticBezierTo(p.dx + r * .1, p.dy - r * .6, p.dx + r * .55, p.dy - r * .45)
          ..quadraticBezierTo(p.dx + r * .35, p.dy + r * .05, p.dx - r * .15, p.dy + r * .15)
          ..close();
        canvas.drawPath(f, col);
        canvas.drawPath(f, stroke..strokeWidth = r * .1);
      }
    case 'treat_fish':
      final f = Path()
        ..moveTo(c.dx - r * .7, c.dy)
        ..quadraticBezierTo(c.dx - r * .1, c.dy - r * .65, c.dx + r * .45, c.dy)
        ..quadraticBezierTo(c.dx - r * .1, c.dy + r * .65, c.dx - r * .7, c.dy)
        ..close();
      final tail = Path()
        ..moveTo(c.dx + r * .4, c.dy)
        ..lineTo(c.dx + r * .9, c.dy - r * .4)
        ..lineTo(c.dx + r * .9, c.dy + r * .4)
        ..close();
      canvas.drawPath(tail, c2);
      canvas.drawPath(tail, stroke);
      canvas.drawPath(f, c1);
      canvas.drawPath(f, stroke);
      canvas.drawCircle(c.translate(-r * .35, -r * .08), r * .08, Paint()..color = MamColors.outline);
    case 'treat_milk':
      final glass = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: r * 1.0, height: r * 1.5), Radius.circular(r * .2));
      canvas.drawRRect(glass, c1);
      canvas.drawRect(Rect.fromLTWH(c.dx - r * .5, c.dy - r * .75, r, r * .3), Paint()..color = Color(item.color2));
      canvas.drawRRect(glass, stroke);
    default:
      if (item.category == ItemCategory.room) {
        final rr = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: r * 1.8, height: r * 1.8), Radius.circular(r * .35));
        canvas.drawRRect(rr, c1);
        canvas.drawOval(Rect.fromCenter(center: c.translate(0, r * .45), width: r * 1.4, height: r * .55), c2);
        canvas.drawRRect(rr, stroke);
      } else if (item.category == ItemCategory.plant) {
        paintPottedPlant(canvas, item, c.translate(0, r * .9), r * 1.8, stroke);
      }
  }
}

/// Chậu cây trang trí 2.5D; [base] là đáy chậu, [h] là chiều cao.
void paintPottedPlant(Canvas canvas, ShopItem item, Offset base, double h, Paint stroke) {
  if (paintBambooPot(canvas, item, base, h, stroke)) return;
  final w = h * .5;
  // Bóng tiếp xúc dưới đáy chậu.
  canvas.drawOval(
    Rect.fromCenter(center: base.translate(0, 1.5), width: w * .95, height: h * .1),
    Paint()..color = Colors.black.withValues(alpha: .10),
  );
  final pot = Path()
    ..moveTo(base.dx - w * .5, base.dy - h * .38)
    ..lineTo(base.dx + w * .5, base.dy - h * .38)
    ..lineTo(base.dx + w * .38, base.dy)
    ..lineTo(base.dx - w * .38, base.dy)
    ..close();
  final leaf = Paint()..color = Color(item.color);
  final leaf2 = Paint()..color = Color(item.color2);
  switch (item.id) {
    case 'plant_cactus':
      final body = RRect.fromRectAndRadius(
          Rect.fromCenter(center: base.translate(0, -h * .62), width: w * .55, height: h * .55), Radius.circular(w * .28));
      canvas.drawRRect(body, leaf);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: base.translate(-w * .1, -h * .64), width: w * .14, height: h * .38), Radius.circular(w * .07)),
        Paint()..color = Colors.white.withValues(alpha: .22),
      );
      canvas.drawRRect(body, stroke);
      final arm = RRect.fromRectAndRadius(
          Rect.fromCenter(center: base.translate(w * .38, -h * .7), width: w * .25, height: h * .26), Radius.circular(w * .12));
      canvas.drawRRect(arm, leaf);
      canvas.drawRRect(arm, stroke);
      canvas.drawCircle(base.translate(0, -h * .92), w * .1, leaf2);
    case 'plant_monstera':
      for (final (a, l) in [(-0.7, .62), (0.0, .7), (0.7, .6)]) {
        canvas.save();
        canvas.translate(base.dx, base.dy - h * .38);
        canvas.rotate(a);
        final p = Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(-w * .5, -h * l * .6, 0, -h * l)
          ..quadraticBezierTo(w * .5, -h * l * .6, 0, 0)
          ..close();
        canvas.drawPath(p, a == 0 ? leaf : leaf2);
        canvas.drawLine(
          Offset(0, -h * l * .12),
          Offset(0, -h * l * .82),
          Paint()
            ..color = Colors.white.withValues(alpha: .30)
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawPath(p, stroke);
        canvas.restore();
      }
    case 'plant_sunflower':
      canvas.drawLine(base.translate(0, -h * .38), base.translate(0, -h * .75), Paint()
        ..color = Color(item.color2)
        ..strokeWidth = w * .1);
      final c = base.translate(0, -h * .82);
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * w * .22, w * .14, leaf);
      }
      canvas.drawCircle(c, w * .16, Paint()..color = const Color(0xFF8A6A5A));
      canvas.drawCircle(c, w * .38, stroke..style = PaintingStyle.stroke);
  }
  final potRect = Rect.fromLTRB(base.dx - w * .5, base.dy - h * .38, base.dx + w * .5, base.dy);
  canvas.drawPath(
    pot,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: const [Color(0xFFFFC9A8), Color(0xFFF6B48F), Color(0xFFE39A74)],
      ).createShader(potRect),
  );
  final rim = RRect.fromRectAndRadius(
    Rect.fromCenter(center: base.translate(0, -h * .37), width: w * 1.08, height: h * .10),
    Radius.circular(h * .04),
  );
  canvas.drawRRect(rim, Paint()..color = const Color(0xFFFFC6A2));
  canvas.drawPath(pot, stroke);
  canvas.drawRRect(rim, stroke);
}

/// Căn phòng 2.5D của thú: tường chuyển sắc, sàn có khối, cửa sổ đổi cảnh theo
/// giờ thực (Sáng / Hoàng hôn / Đêm sao), ánh nắng xiên, kệ sách và chậu cây.
class RoomPainter extends CustomPainter {
  RoomPainter({required this.room, required this.plant, required this.dark, this.hour = 10});
  final String room;
  final String plant;
  final bool dark;
  final int hour;

  @override
  void paint(Canvas canvas, Size size) {
    final item = itemById(room) ?? shopItems.firstWhere((i) => i.id == 'room_cream');
    final w = size.width, h = size.height;
    final isNightRoom = room == 'room_starry_attic' || room == 'room_moon';
    final isOutdoor = room == 'room_spring_meadow' || room == 'room_bamboo';
    final isNight = dark || isNightRoom || hour >= 20 || hour < 5;
    final isSunset = !isNight && (hour >= 17 && hour < 20 || room == 'room_peach');

    var wall = Color(item.color);
    var floor = Color(item.color2);
    if (dark && !isNightRoom) {
      wall = Color.lerp(wall, const Color(0xFF1B2238), .78)!;
      floor = Color.lerp(floor, const Color(0xFF1B2238), .62)!;
    } else if (isNight && !isNightRoom) {
      wall = Color.lerp(wall, const Color(0xFF29325A), .24)!;
      floor = Color.lerp(floor, const Color(0xFF29325A), .16)!;
    } else if (isSunset && room != 'room_peach') {
      wall = Color.lerp(wall, const Color(0xFFFFD8BC), .22)!;
    }

    final outline = Paint()
      ..color = MamColors.outline.withValues(alpha: dark ? .45 : .78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round;

    // 1. Nền tường chuyển sắc 2.5D.
    final floorTop = h * .70;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w, floorTop),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(wall, Colors.white, dark ? .04 : .25)!,
            wall,
            Color.lerp(wall, const Color(0xFF3E355C), dark ? .18 : .06)!,
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, floorTop)),
    );

    // 2. Sàn nhà có chiều sâu + len chân tường (trừ ngoài trời).
    canvas.drawRect(
      Rect.fromLTWH(0, floorTop, w, h - floorTop),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            floor,
            Color.lerp(floor, const Color(0xFF2E2744), dark ? .25 : .08)!,
          ],
        ).createShader(Rect.fromLTWH(0, floorTop, w, h - floorTop)),
    );
    if (!isOutdoor && room != 'room_lotus') {
      canvas.drawRect(
        Rect.fromLTWH(0, floorTop - h * .022, w, h * .024),
        Paint()..color = Color.lerp(floor, Colors.white, dark ? .08 : .38)!,
      );
      canvas.drawLine(
        Offset(0, floorTop),
        Offset(w, floorTop),
        Paint()..color = Colors.black.withValues(alpha: dark ? .2 : .07)..strokeWidth = 1.2,
      );
    }

    // 3. Cửa sổ 2.5D đổi cảnh Sáng / Hoàng hôn / Đêm sao.
    if (!isOutdoor) {
      final winRect = Rect.fromLTWH(w * .08, h * .11, w * .25, h * .31);
      final win = RRect.fromRectAndRadius(winRect, const Radius.circular(14));
      // Bóng mềm sau khung cửa sổ.
      canvas.drawRRect(
        win.shift(const Offset(0, 3)),
        Paint()..color = Colors.black.withValues(alpha: dark ? .22 : .08),
      );
      canvas.save();
      canvas.clipRRect(win);
      final skyColors = isNight
          ? const [Color(0xFF1E2952), Color(0xFF3B4D8A)]
          : isSunset
              ? const [Color(0xFFFFAE82), Color(0xFFFFE1B8)]
              : const [Color(0xFFC3E5FF), Color(0xFFEEF8FF)];
      canvas.drawRect(
        winRect,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: skyColors).createShader(winRect),
      );
      if (isNight) {
        // Trăng khuyết & sao lấp lánh.
        final mc = Offset(winRect.left + winRect.width * .72, winRect.top + winRect.height * .28);
        canvas.drawCircle(mc, h * .04, Paint()..color = const Color(0xFFFFECA8));
        canvas.drawCircle(mc.translate(h * .018, -h * .01), h * .034, Paint()..color = const Color(0xFF283668));
        for (final (sx, sy, sr) in [(.24, .24, 1.8), (.42, .18, 1.3), (.32, .48, 1.5), (.66, .55, 1.4)]) {
          canvas.drawCircle(Offset(winRect.left + winRect.width * sx, winRect.top + winRect.height * sy), sr,
              Paint()..color = const Color(0xFFFFF5CC).withValues(alpha: .9));
        }
      } else {
        // Mặt trời + mây bồng bềnh.
        final sunC = Offset(winRect.left + winRect.width * .74, winRect.top + winRect.height * (isSunset ? .52 : .26));
        canvas.drawCircle(
          sunC,
          h * .08,
          Paint()
            ..shader = RadialGradient(
              colors: [
              (isSunset ? const Color(0xFFFFCE7A) : const Color(0xFFFFEE9C)).withValues(alpha: .65),
              (isSunset ? const Color(0xFFFFCE7A) : const Color(0xFFFFEE9C)).withValues(alpha: 0),
            ],
            ).createShader(Rect.fromCircle(center: sunC, radius: h * .08)),
        );
        canvas.drawCircle(sunC, h * .036, Paint()..color = isSunset ? const Color(0xFFFFCA74) : const Color(0xFFFFE588));
        final cloudP = Paint()..color = Colors.white.withValues(alpha: isSunset ? .72 : .88);
        final cBase = Offset(winRect.left + winRect.width * .34, winRect.top + winRect.height * .64);
        canvas.drawCircle(cBase, h * .03, cloudP);
        canvas.drawCircle(cBase.translate(h * .032, -h * .01), h * .034, cloudP);
        canvas.drawCircle(cBase.translate(h * .062, 0), h * .026, cloudP);
      }
      // Phản chiếu kính cửa sổ chéo nhẹ.
      canvas.drawLine(
        Offset(winRect.left + winRect.width * .12, winRect.top + winRect.height * .82),
        Offset(winRect.left + winRect.width * .42, winRect.top + winRect.height * .20),
        Paint()..color = Colors.white.withValues(alpha: .22)..strokeWidth = 6..strokeCap = StrokeCap.round,
      );
      canvas.restore();
      // Song cửa & khung trắng kem 2.5D.
      final framePaint = Paint()
        ..color = dark ? const Color(0xFF475078) : const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2;
      canvas.drawLine(Offset(winRect.center.dx, winRect.top), Offset(winRect.center.dx, winRect.bottom), framePaint..strokeWidth = 3.0);
      canvas.drawLine(Offset(winRect.left, winRect.top + winRect.height * .58), Offset(winRect.right, winRect.top + winRect.height * .58), framePaint);
      canvas.drawRRect(win, framePaint..strokeWidth = 4.2);
      canvas.drawRRect(win, outline);
      // Bậu cửa sổ dưới.
      final sill = RRect.fromRectAndRadius(
        Rect.fromLTWH(winRect.left - 5, winRect.bottom - 2, winRect.width + 10, h * .032),
        const Radius.circular(4),
      );
      canvas.drawRRect(sill, Paint()..color = dark ? const Color(0xFF56608B) : const Color(0xFFFFFBF6));
      canvas.drawRRect(sill, outline);

      // Tia nắng xiên dịu từ cửa sổ xuống sàn (Sáng & Hoàng hôn).
      if (!isNight) {
        final beamPath = Path()
          ..moveTo(winRect.left + winRect.width * .15, winRect.bottom)
          ..lineTo(winRect.right, winRect.bottom)
          ..lineTo(winRect.right + w * .26, h * .88)
          ..lineTo(winRect.left + w * .12, h * .88)
          ..close();
        canvas.drawPath(
          beamPath,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                (isSunset ? const Color(0xFFFFBE7A) : const Color(0xFFFFF5C2)).withValues(alpha: .24),
                (isSunset ? const Color(0xFFFFBE7A) : const Color(0xFFFFF5C2)).withValues(alpha: 0),
              ],
            ).createShader(Rect.fromLTWH(winRect.left, winRect.bottom, w * .52, h * .5)),
        );
      }
    }

    // 4. Kệ gỗ 2.5D + sách có gáy + đèn ngủ mini bật sáng ban đêm.
    if (!isOutdoor && room != 'room_lotus') {
      final shelfRect = Rect.fromLTWH(w * .65, h * .30, w * .27, h * .03);
      canvas.drawRRect(
        RRect.fromRectAndRadius(shelfRect.shift(const Offset(0, 4)), const Radius.circular(4)),
        Paint()..color = Colors.black.withValues(alpha: dark ? .25 : .10),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(shelfRect, const Radius.circular(4)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? const [Color(0xFF7D5A47), Color(0xFF5B3F31)]
                : const [Color(0xFFFBC49D), Color(0xFFE39E72)],
          ).createShader(shelfRect),
      );
      const bookCols = [Color(0xFFB9A7FF), Color(0xFF6FD3B0), Color(0xFFF7A7BC)];
      for (var i = 0; i < 3; i++) {
        final bh = h * (.105 - i * .012);
        final b = Rect.fromLTWH(w * .675 + i * w * .042, shelfRect.top - bh, w * .034, bh);
        final rr = RRect.fromRectAndRadius(b, const Radius.circular(3));
        canvas.drawRRect(rr, Paint()..color = bookCols[i]);
        canvas.drawLine(
          Offset(b.left + 2, b.top + bh * .22),
          Offset(b.right - 2, b.top + bh * .22),
          Paint()..color = Colors.white.withValues(alpha: .55)..strokeWidth = 1.6,
        );
        canvas.drawRRect(rr, outline..strokeWidth = 1.2);
      }
      // Đèn bàn mini bên phải kệ (phát sáng ấm vào buổi tối).
      final lampBase = Offset(w * .855, shelfRect.top);
      if (isNight) {
        canvas.drawCircle(
          lampBase.translate(0, -h * .06),
          w * .16,
          Paint()
            ..shader = RadialGradient(
              colors: [const Color(0xFFFFE08A).withValues(alpha: .36), const Color(0xFFFFE08A).withValues(alpha: 0)],
            ).createShader(Rect.fromCircle(center: lampBase.translate(0, -h * .06), radius: w * .16)),
        );
      }
      canvas.drawRect(Rect.fromCenter(center: lampBase.translate(0, -h * .02), width: w * .018, height: h * .04),
          Paint()..color = const Color(0xFF8B735B));
      final lampDome = Path()
        ..moveTo(lampBase.dx - w * .036, lampBase.dy - h * .035)
        ..lineTo(lampBase.dx - w * .022, lampBase.dy - h * .085)
        ..lineTo(lampBase.dx + w * .022, lampBase.dy - h * .085)
        ..lineTo(lampBase.dx + w * .036, lampBase.dy - h * .035)
        ..close();
      canvas.drawPath(lampDome, Paint()..color = isNight ? const Color(0xFFFFE8A3) : const Color(0xFFFFF4D9));
      canvas.drawPath(lampDome, outline..strokeWidth = 1.2);
    }

    // 5. Bối cảnh riêng từng chủ đề phòng.
    paintV5Room(canvas, size, room, dark);

    // 6. Thảm dệt êm giữa sàn.
    final rugRect = Rect.fromCenter(center: Offset(w * .5, h * .86), width: w * .64, height: h * .17);
    canvas.drawOval(
      rugRect.shift(const Offset(0, 2.5)),
      Paint()..color = Colors.black.withValues(alpha: dark ? .18 : .06),
    );
    final rugBase = Color.lerp(floor, Colors.white, dark ? .10 : .52)!;
    canvas.drawOval(
      rugRect,
      Paint()
        ..shader = RadialGradient(
          colors: [Color.lerp(rugBase, Colors.white, .25)!, rugBase],
        ).createShader(rugRect),
    );
    canvas.drawOval(
      rugRect.deflate(6),
      Paint()
        ..color = Color.lerp(floor, MamColors.outline, .22)!.withValues(alpha: .28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // 7. Chậu cây trang trí.
    final deco = itemById(plant);
    if (deco != null) {
      paintPottedPlant(canvas, deco, Offset(w * .86, h * .9), h * .36, outline..color = MamColors.outline..strokeWidth = 1.8);
    }
  }

  @override
  bool shouldRepaint(RoomPainter old) => old.room != room || old.plant != plant || old.dark != dark || old.hour != hour;
}

/// Ô xem trước một vật phẩm.
class ItemArt extends StatelessWidget {
  const ItemArt(this.item, {super.key, this.size = 48});
  final ShopItem item;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _ItemPainter(item)),
        ),
      );
}

class _ItemPainter extends CustomPainter {
  _ItemPainter(this.item);
  final ShopItem item;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100);
    paintItemArt(canvas, item, const Offset(50, 50), 34);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ItemPainter old) => old.item.id != item.id;
}
