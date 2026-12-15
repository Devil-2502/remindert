import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Bạn Mầm: nhân vật đồng hành của ReminderT — một hạt mầm tròn với hai lá
/// non. Vẽ bằng vector (CustomPainter) nên sắc nét ở mọi kích cỡ, cùng một
/// bảng màu và tỷ lệ ở mọi nơi xuất hiện.
///
/// Chỉ xuất hiện có chọn lọc: lần đầu mở app, màn chưa có dữ liệu, khi xong
/// hết việc hôm nay, khi bắt đầu / xong phiên tập trung và lúc tổng kết ngày.
/// Người dùng tắt được trong Cài đặt (khi tắt, nơi đó dùng minh hoạ thường).
enum Mood {
  happy, // Cười nhẹ.
  cheer, // Mừng rỡ: mắt cười, tay giơ lên, lấp lánh.
  focus, // Tập trung: mắt hiền, tay ôm lá.
  sleepy, // Buồn ngủ / nghỉ ngơi: mắt nhắm, chữ z.
  wave, // Chào: vẫy tay.
  curious, // Tò mò (màn trống): mắt to, đầu hơi nghiêng.
}

/// Bảng màu cố định của Bạn Mầm (giống nhau ở nền sáng và tối).
abstract final class MamColors {
  static const body = Color(0xFFFFE4C9); // Kem đào.
  static const bodyShade = Color(0xFFF6CBA6);
  static const outline = Color(0xFF3E3266); // Xanh tím đậm.
  static const leaf = Color(0xFF6FD3B0); // Mint.
  static const leafDark = Color(0xFF3FAE8A);
  static const cheek = Color(0xFFF7A7BC);
  static const sparkle = Color(0xFFB9A7FF); // Lavender.
}

/// Nhân vật (không có lời). [size] là cạnh hình vuông.
class Mam extends StatelessWidget {
  const Mam({super.key, this.mood = Mood.happy, this.size = 96, this.semanticLabel});
  final Mood mood;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final art = SizedBox.square(dimension: size, child: CustomPaint(painter: MamPainter(mood)));
    final entrance = context.effectsOn
        ? TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.85, end: 1),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: art,
          )
        : art;
    return semanticLabel == null ? ExcludeSemantics(child: entrance) : Semantics(label: semanticLabel, image: true, child: entrance);
  }
}

/// Bạn Mầm kèm một lời nhắn ngắn trong bong bóng thoại. Khi người dùng tắt
/// nhân vật thì chỉ hiện lời nhắn (nếu [keepTextWhenHidden]) hoặc không gì cả.
class CompanionSays extends StatelessWidget {
  const CompanionSays({
    super.key,
    required this.text,
    this.mood = Mood.happy,
    this.size = 72,
    this.keepTextWhenHidden = false,
    this.action,
  });
  final String text;
  final Mood mood;
  final double size;
  final bool keepTextWhenHidden;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final show = companionOn(context);
    if (!show && !keepTextWhenHidden) return const SizedBox.shrink();
    final colors = context.colors;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm + 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(text, style: context.text.bodyMedium),
        ?action,
      ]),
    );
    if (!show) return bubble;
    return Semantics(
      container: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Mam(mood: mood, size: size),
        const SizedBox(width: Gap.sm),
        Flexible(child: bubble),
      ]),
    );
  }
}

/// Người dùng có bật Bạn Mầm không (đọc từ theme).
bool companionOn(BuildContext context) => Theme.of(context).extension<Prefs>()?.companion ?? true;

class MamPainter extends CustomPainter {
  MamPainter(this.mood);
  final Mood mood;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100; // Vẽ trên lưới 100 × 100.
    canvas.save();
    canvas.scale(s);
    if (mood == Mood.curious) {
      canvas.translate(50, 60);
      canvas.rotate(-0.08);
      canvas.translate(-50, -60);
    }
    final stroke = Paint()
      ..color = MamColors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..style = PaintingStyle.fill;

    // Bóng đổ mềm có chiều sâu dưới chân.
    final shadowRect = Rect.fromCenter(center: const Offset(50, 93), width: 50, height: 9);
    canvas.drawOval(
      shadowRect,
      Paint()
        ..shader = RadialGradient(
          colors: [MamColors.outline.withValues(alpha: .18), MamColors.outline.withValues(alpha: 0)],
        ).createShader(shadowRect),
    );

    // Lá (vẽ trước thân để cuống nằm sau).
    _leaf(canvas, const Offset(50, 34), -0.55, mood == Mood.sleepy ? 0.75 : 1, stroke);
    _leaf(canvas, const Offset(50, 34), 0.55, mood == Mood.sleepy ? 0.75 : 1, stroke, mirror: true);
    final stem = Path()
      ..moveTo(50, 40)
      ..quadraticBezierTo(49, 33, 50, 27);
    canvas.drawPath(stem, stroke);

    // Tay (sau thân khi giơ lên).
    final arm = Paint()
      ..color = MamColors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    switch (mood) {
      case Mood.cheer:
        canvas.drawLine(const Offset(27, 60), const Offset(16, 46), arm);
        canvas.drawLine(const Offset(73, 60), const Offset(84, 46), arm);
      case Mood.wave:
        canvas.drawLine(const Offset(27, 66), const Offset(20, 74), arm);
        canvas.drawLine(const Offset(73, 60), const Offset(85, 48), arm);
        canvas.drawArc(Rect.fromCircle(center: const Offset(85, 48), radius: 6), -2.4, 1.2, false, arm..strokeWidth = 1.8);
        arm.strokeWidth = 2.6;
      default:
        canvas.drawLine(const Offset(27, 66), const Offset(20, 74), arm);
        canvas.drawLine(const Offset(73, 66), const Offset(80, 74), arm);
    }

    // Thân: hạt tròn mềm mại với đổ khối 3D và ánh sáng góc trên trái.
    final body = Path()
      ..moveTo(50, 38)
      ..cubicTo(72, 38, 78, 56, 76, 70)
      ..cubicTo(74, 84, 63, 90, 50, 90)
      ..cubicTo(37, 90, 26, 84, 24, 70)
      ..cubicTo(22, 56, 28, 38, 50, 38)
      ..close();
    final bodyBounds = const Rect.fromLTRB(23, 38, 77, 90);
    canvas.drawPath(
      body,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.45),
          radius: 1.05,
          colors: [Color(0xFFFFF6EB), MamColors.body, Color(0xFFF2BC91)],
          stops: [0.0, 0.58, 1.0],
        ).createShader(bodyBounds),
    );
    canvas.save();
    canvas.clipPath(body);
    // Bóng ấm ở đáy + vệt sáng bóng mềm trên trán.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 93), width: 72, height: 24),
      fill..color = MamColors.bodyShade.withValues(alpha: .65),
    );
    canvas.save();
    canvas.translate(37, 48);
    canvas.rotate(-0.45);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 14, height: 6.5),
      Paint()..color = Colors.white.withValues(alpha: .55),
    );
    canvas.restore();
    canvas.restore();
    canvas.drawPath(body, stroke);

    // Má hồng tán mềm (airbrush).
    for (final cx in [34.5, 65.5]) {
      final r = Rect.fromCenter(center: Offset(cx, 70), width: 12.5, height: 8);
      canvas.drawOval(
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [MamColors.cheek.withValues(alpha: .88), MamColors.cheek.withValues(alpha: 0)],
          ).createShader(r),
      );
    }

    // Mắt long lanh có chiều sâu và 2 điểm bắt sáng.
    void jewelEye(Offset c, double r) {
      canvas.drawCircle(c, r, fill..color = MamColors.outline);
      // Phản chiếu tím dịu ở nửa dưới tròng mắt.
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r * .72),
        0.35,
        math.pi - 0.7,
        false,
        Paint()
          ..color = const Color(0xFF9F8CFF).withValues(alpha: .65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * .28
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(c.translate(-r * .32, -r * .32), r * .36, Paint()..color = Colors.white);
      canvas.drawCircle(c.translate(r * .32, r * .28), r * .17, Paint()..color = Colors.white.withValues(alpha: .9));
    }

    switch (mood) {
      case Mood.cheer:
        _arcEye(canvas, const Offset(41, 63), stroke, up: true);
        _arcEye(canvas, const Offset(59, 63), stroke, up: true);
      case Mood.sleepy:
        _arcEye(canvas, const Offset(41, 64), stroke, up: false);
        _arcEye(canvas, const Offset(59, 64), stroke, up: false);
      case Mood.focus:
        canvas.drawLine(const Offset(37.5, 63), const Offset(44.5, 63), stroke);
        canvas.drawLine(const Offset(55.5, 63), const Offset(62.5, 63), stroke);
      case Mood.curious:
        jewelEye(const Offset(40.5, 62), 4.5);
        jewelEye(const Offset(59.5, 62), 4.5);
      default:
        jewelEye(const Offset(40.5, 63), 3.7);
        jewelEye(const Offset(59.5, 63), 3.7);
    }

    // Miệng.
    switch (mood) {
      case Mood.cheer:
        final mouth = Path()
          ..moveTo(44.5, 69.5)
          ..quadraticBezierTo(50, 78.5, 55.5, 69.5)
          ..close();
        canvas.drawPath(mouth, fill..color = const Color(0xFF8B3A5E));
        canvas.save();
        canvas.clipPath(mouth);
        canvas.drawOval(Rect.fromCenter(center: const Offset(50, 76), width: 8, height: 5), Paint()..color = const Color(0xFFF48FB1));
        canvas.restore();
        canvas.drawPath(mouth, stroke..strokeWidth = 1.9);
        stroke.strokeWidth = 2.2;
      case Mood.sleepy:
        canvas.drawCircle(const Offset(50, 72), 1.8, stroke..strokeWidth = 1.9);
        stroke.strokeWidth = 2.2;
      case Mood.curious:
        canvas.drawCircle(const Offset(50, 72), 2.3, fill..color = const Color(0xFF8B3A5E));
        canvas.drawCircle(const Offset(50, 72), 2.3, stroke..strokeWidth = 1.6);
        stroke.strokeWidth = 2.2;
      default:
        canvas.drawArc(Rect.fromCenter(center: const Offset(50, 69), width: 9, height: 7), 0.3, math.pi - 0.6, false, stroke);
    }

    // Trang trí theo tâm trạng.
    if (mood == Mood.cheer) {
      _sparkle(canvas, const Offset(14, 30), 5);
      _sparkle(canvas, const Offset(87, 28), 4);
      _sparkle(canvas, const Offset(80, 14), 2.6);
    }
    if (mood == Mood.sleepy) {
      final z = Paint()
        ..color = MamColors.sparkle
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final (x, y, r) in [(74.0, 28.0, 4.5), (84.0, 18.0, 3.2)]) {
        canvas.drawPath(
            Path()
              ..moveTo(x - r, y - r)
              ..lineTo(x + r, y - r)
              ..lineTo(x - r, y + r)
              ..lineTo(x + r, y + r),
            z);
      }
    }
    if (mood == Mood.focus) {
      // Một chiếc lá nhỏ ôm trước ngực.
      final p = Path()
        ..moveTo(44, 82)
        ..quadraticBezierTo(50, 72, 57, 78)
        ..quadraticBezierTo(51, 86, 44, 82)
        ..close();
      canvas.drawPath(p, fill..color = MamColors.leaf);
      canvas.drawPath(p, stroke..strokeWidth = 2);
    }
    canvas.restore();
  }

  void _leaf(Canvas canvas, Offset base, double angle, double scale, Paint stroke, {bool mirror = false}) {
    canvas.save();
    canvas.translate(base.dx, base.dy - 6);
    canvas.rotate(angle);
    canvas.scale(mirror ? -scale : scale, scale);
    final p = Path()
      ..moveTo(0, 0)
      ..cubicTo(-4, -10, -16, -16, -24, -12)
      ..cubicTo(-20, -2, -8, 4, 0, 0)
      ..close();
    canvas.drawPath(
      p,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFA0F2D4), MamColors.leaf, MamColors.leafDark],
        ).createShader(const Rect.fromLTRB(-24, -16, 0, 4)),
    );
    // Vệt nắng mảnh trên mép lá + gân lá cong.
    final vein = Paint()
      ..color = MamColors.leafDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(Path()..moveTo(-2, -1)..quadraticBezierTo(-10, -6, -18, -10), vein);
    canvas.drawLine(const Offset(-9, -5), const Offset(-13, -11), vein..strokeWidth = 1.0);
    canvas.drawLine(const Offset(-12, -7), const Offset(-16, -4), vein);
    canvas.drawPath(p, stroke);
    canvas.restore();
  }

  void _arcEye(Canvas canvas, Offset c, Paint stroke, {required bool up}) {
    final r = Rect.fromCenter(center: c, width: 8, height: 7);
    canvas.drawArc(r, up ? math.pi + 0.3 : 0.3, math.pi - 0.6, false, stroke);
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
  bool shouldRepaint(MamPainter old) => old.mood != mood;
}

/// Lời nhắn của Bạn Mầm: ngắn, tích cực, không trách móc.
abstract final class MamSays {
  static String allDone(int count) => count <= 1 ? 'Xong việc hôm nay rồi! Nghỉ ngơi chút nhé.' : 'Xong hết $count việc hôm nay. Tuyệt quá!';
  static const emptyToday = 'Hôm nay còn trống. Thêm một việc nhỏ để bắt đầu nhé?';
  static const focusStart = 'Mình ngồi cạnh bạn nhé. Cứ từ từ thôi.';
  static String focusDone(int minutes) => 'Bạn vừa tập trung $minutes phút. Giỏi lắm!';
  static const breakDone = 'Nghỉ xong rồi. Sẵn sàng thì mình làm tiếp nha.';
  static String review(int done) => done == 0
      ? 'Ngày nào cũng có lúc chậm lại. Ngày mai mình thử tiếp nhé.'
      : 'Hôm nay bạn đã xong $done việc. Cảm ơn bạn đã cố gắng!';
  static const welcome = 'Chào bạn! Mình là Mầm. Mình sẽ giúp bạn sắp xếp ngày và nhớ những việc quan trọng.';
}
