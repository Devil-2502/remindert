import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/companion_models.dart';
import 'cat.dart' show CatMood;
import 'companion.dart' show MamColors;
import 'panda.dart';
import 'pet_visual.dart' show plushAssetFor;
import 'theme.dart';

/// 5.1: bộ minh hoạ gấu trúc thống nhất cho trạng thái của app.
///
/// Mọi cảnh dùng cùng một khung: vòng nền pastel, bé gấu trúc ôm tre ở giữa,
/// một đạo cụ nhỏ kể chuyện (mặt trời, trăng, mây mất mạng...). Chủ đề mùa
/// chỉ thêm đạo cụ mùa (cành mai, đèn lồng, cây thông) và đổi màu nhấn.
/// Khi người dùng tắt nhân vật, cảnh thay bằng biểu tượng đơn giản.
enum PandaSceneKind { empty, allDone, error, offline, morning, evening }

/// Gấu trúc mặc định cho minh hoạ (không phụ thuộc thú cưng của người dùng).
final _illustrationPanda = Pet(species: 'panda', name: '', coat: 'p_classic', adoptedAt: DateTime(2026), growth: 40);
Pet get illustrationPanda => _illustrationPanda;

CatMood _moodFor(PandaSceneKind k) => switch (k) {
      PandaSceneKind.empty => CatMood.idle,
      PandaSceneKind.allDone => CatMood.celebrate,
      PandaSceneKind.error => CatMood.focus,
      PandaSceneKind.offline => CatMood.sleep,
      PandaSceneKind.morning => CatMood.happy,
      PandaSceneKind.evening => CatMood.sleep,
    };

IconData _fallbackIcon(PandaSceneKind k) => switch (k) {
      PandaSceneKind.empty => Icons.inbox_rounded,
      PandaSceneKind.allDone => Icons.celebration_rounded,
      PandaSceneKind.error => Icons.error_outline_rounded,
      PandaSceneKind.offline => Icons.cloud_off_rounded,
      PandaSceneKind.morning => Icons.wb_sunny_rounded,
      PandaSceneKind.evening => Icons.nightlight_round,
    };

/// Buổi trong ngày cho lời chào / minh hoạ.
PandaSceneKind greetingSceneFor(DateTime now) =>
    now.hour >= 5 && now.hour < 17 ? PandaSceneKind.morning : PandaSceneKind.evening;

class PandaScene extends StatefulWidget {
  const PandaScene({super.key, required this.kind, this.size = 160, this.semanticLabel});
  final PandaSceneKind kind;
  final double size;
  final String? semanticLabel;

  @override
  State<PandaScene> createState() => _PandaSceneState();
}

class _PandaSceneState extends State<PandaScene> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  void _sync() {
    final animate = context.effectsOn;
    if (animate && _c == null) {
      // Chuyển động nhẹ 2 vòng rồi dừng ở hình tĩnh: không vẽ lại mãi (đỡ pin, cuộn mượt).
      _c = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat(count: 2);
    } else if (!animate && _c != null) {
      _c!.dispose();
      _c = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = Theme.of(context).extension<Prefs>();
    final s = widget.size;
    final c = context.colors;
    if (prefs != null && !prefs.companion) {
      // Người dùng tắt nhân vật: biểu tượng đơn giản cùng kích thước.
      return Semantics(
        label: widget.semanticLabel,
        child: SizedBox(
          width: s,
          height: s * .7,
          child: Center(
            child: Container(
              width: s * .5,
              height: s * .5,
              decoration: BoxDecoration(color: c.primaryContainer, shape: BoxShape.circle),
              child: Icon(_fallbackIcon(widget.kind), size: s * .24, color: c.onPrimaryContainer),
            ),
          ),
        ),
      );
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final brand = context.brand;
    final mood = _moodFor(widget.kind);
    final asset = plushAssetFor('panda', mood);
    final blobColor = Color.alphaBlend(c.primary.withValues(alpha: dark ? .22 : .12), c.surface);

    Widget vectorFallback(double? t) => CustomPaint(
          size: Size(s, s * .84),
          painter: PandaScenePainter(
            kind: widget.kind,
            t: t,
            blob: blobColor,
            accent: brand.accent,
            mint: brand.mint,
            season: brand.season,
            dark: dark,
          ),
        );

    Widget buildScene(double? t) {
      if (asset == null) return vectorFallback(t);
      final h = s * .84;
      final phase = (t ?? 0) * 2 * math.pi;
      final breath = t == null ? 0.0 : math.sin(phase);
      final auraBase = switch (widget.kind) {
        PandaSceneKind.allDone => brand.mint,
        PandaSceneKind.morning => const Color(0xFFFFC857),
        PandaSceneKind.evening => c.primary,
        PandaSceneKind.error => brand.accent,
        PandaSceneKind.offline => c.outline,
        PandaSceneKind.empty => c.primary,
      };
      final badgeSpec = switch (widget.kind) {
        PandaSceneKind.morning => (Icons.wb_sunny_rounded, const Color(0xFFF5A623)),
        PandaSceneKind.evening => (Icons.nightlight_round, const Color(0xFFFFD56B)),
        PandaSceneKind.error => (Icons.priority_high_rounded, brand.accent),
        PandaSceneKind.offline => (Icons.cloud_off_rounded, c.onSurfaceVariant),
        PandaSceneKind.allDone || PandaSceneKind.empty => null,
      };
      final petSize = s * .74;
      return SizedBox(
        width: s,
        height: h,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Vầng sáng studio dịu đồng bộ chủ đề sáng/tối.
            Container(
              width: s * .76,
              height: s * .76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    auraBase.withValues(alpha: dark ? .30 : .22),
                    auraBase.withValues(alpha: dark ? .10 : .07),
                    auraBase.withValues(alpha: 0),
                  ],
                  stops: const [0.0, 0.58, 1.0],
                ),
              ),
            ),
            // Bóng tiếp xúc mềm dưới chân gấu bông 3D.
            Positioned(
              bottom: h * .05,
              child: Container(
                width: s * .42,
                height: s * .08,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(s),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? .36 : .14),
                      blurRadius: s * .08,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
            // Hoạ tiết lá tre / sao lấp lánh / chủ đề mùa nhẹ phía sau.
            Positioned.fill(
              child: CustomPaint(
                painter: _SceneAccentPainter(
                  kind: widget.kind,
                  mint: brand.mint,
                  accent: brand.accent,
                  season: brand.season,
                  dark: dark,
                  t: t,
                ),
              ),
            ),
            // Bé gấu trúc 3D Plush với nhịp thở nhẹ.
            Transform.translate(
              offset: Offset(0, -breath * 2.2),
              child: Transform.scale(
                scaleX: 1 - breath * .012,
                scaleY: 1 + breath * .018,
                alignment: Alignment.bottomCenter,
                child: Image.asset(
                  asset,
                  width: petSize,
                  height: petSize,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.high,
                  cacheWidth: (petSize * 3).round(),
                  errorBuilder: (_, _, _) => vectorFallback(t),
                ),
              ),
            ),
            // Huy hiệu ngữ cảnh gọn gàng góc trên phải (sáng/tối/mất mạng/lỗi).
            if (badgeSpec != null)
              Positioned(
                top: h * .06,
                right: s * .10,
                child: Transform.translate(
                  offset: Offset(0, breath * 1.6),
                  child: Container(
                    width: s * .22,
                    height: s * .22,
                    decoration: BoxDecoration(
                      color: dark ? c.surfaceContainerHigh.withValues(alpha: .94) : c.surfaceContainerLowest.withValues(alpha: .96),
                      shape: BoxShape.circle,
                      border: Border.all(color: badgeSpec.$2.withValues(alpha: .42), width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: dark ? .30 : .10),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Icon(badgeSpec.$1, size: s * .115, color: badgeSpec.$2),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final ctl = _c;
    return Semantics(
      label: widget.semanticLabel,
      image: widget.semanticLabel != null,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: ctl == null ? buildScene(null) : AnimatedBuilder(animation: ctl, builder: (_, _) => buildScene(ctl.value)),
        ),
      ),
    );
  }
}

/// Lớp điểm xuyết nhẹ (lá tre, sao nhỏ, chủ đề mùa) quanh nhân vật 3D.
class _SceneAccentPainter extends CustomPainter {
  const _SceneAccentPainter({
    required this.kind,
    required this.mint,
    required this.accent,
    required this.season,
    required this.dark,
    this.t,
  });

  final PandaSceneKind kind;
  final Color mint;
  final Color accent;
  final Season season;
  final bool dark;
  final double? t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final phase = (t ?? 0) * 2 * math.pi;
    final bob = t == null ? 0.0 : math.sin(phase) * 2.5;

    if (kind == PandaSceneKind.allDone) {
      // Lá tre pastel & sao nhỏ ăn mừng quanh Tròn 3D.
      final leaves = [
        (Offset(w * .16, h * .24 - bob), 9.0, -0.5, mint),
        (Offset(w * .84, h * .22 + bob), 8.5, 0.6, accent),
        (Offset(w * .20, h * .66 + bob * .6), 7.5, 0.4, accent.withValues(alpha: .85)),
        (Offset(w * .82, h * .62 - bob * .6), 8.0, -0.7, mint),
      ];
      for (final l in leaves) {
        _drawLeaf(canvas, l.$1, l.$2, l.$3, l.$4);
      }
      _drawSparkle(canvas, Offset(w * .28, h * .14 + bob * .5), 4.5, const Color(0xFFFFD56B));
      _drawSparkle(canvas, Offset(w * .74, h * .15 - bob * .5), 3.8, mint);
    } else if (kind == PandaSceneKind.empty) {
      _drawLeaf(canvas, Offset(w * .82, h * .26 + bob * .7), 9.0, -0.55, mint.withValues(alpha: .85));
      _drawSparkle(canvas, Offset(w * .19, h * .30 - bob * .5), 3.6, accent.withValues(alpha: .75));
    } else if (kind == PandaSceneKind.evening) {
      _drawSparkle(canvas, Offset(w * .20, h * .20 + bob * .4), 4.0, const Color(0xFFFFE08A));
      _drawSparkle(canvas, Offset(w * .28, h * .34 - bob * .4), 2.8, const Color(0xFFFFE08A).withValues(alpha: .8));
    }

    if (season == Season.noel) {
      final r = math.Random(9);
      final snow = Paint()..color = dark ? Colors.white60 : const Color(0xFFB9C7E6);
      for (var i = 0; i < 8; i++) {
        final y = (r.nextDouble() * h + (t ?? 0) * h) % h;
        canvas.drawCircle(Offset(r.nextDouble() * w, y), 1.6, snow);
      }
    } else if (season == Season.tet) {
      final p = Paint()..color = const Color(0xFFFFCC33);
      for (final o in [Offset(w * .15, h * .32), Offset(w * .21, h * .24), Offset(w * .13, h * .44)]) {
        canvas.drawCircle(o, 3.2, p);
      }
    }
  }

  void _drawLeaf(Canvas canvas, Offset at, double len, double angle, Color color) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(angle);
    final p = Path()
      ..moveTo(-len / 2, 0)
      ..quadraticBezierTo(0, -len * .38, len / 2, 0)
      ..quadraticBezierTo(0, len * .38, -len / 2, 0);
    canvas.drawPath(p, Paint()..color = color);
    canvas.restore();
  }

  void _drawSparkle(Canvas canvas, Offset c, double r, Color color) {
    final p = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SceneAccentPainter old) =>
      old.t != t || old.kind != kind || old.season != season || old.mint != mint || old.accent != accent || old.dark != dark;
}

/// Vẽ một cảnh trên khung [size] (tỉ lệ 5:4). Tách riêng để dùng cho ảnh widget.
class PandaScenePainter extends CustomPainter {
  PandaScenePainter({
    required this.kind,
    required this.blob,
    required this.accent,
    required this.mint,
    this.season = Season.none,
    this.dark = false,
    this.t,
  });
  final PandaSceneKind kind;
  final Color blob;
  final Color accent;
  final Color mint;
  final Season season;
  final bool dark;
  final double? t;

  static const _outline = MamColors.outline;

  @override
  void paint(Canvas canvas, Size size) {
    final u = size.width / 125; // Lưới 125 × 100.
    canvas.save();
    canvas.scale(u);
    final phase = (t ?? 0) * 2 * math.pi;
    // Vòng nền.
    canvas.drawCircle(const Offset(62.5, 54), 40, Paint()..color = blob);
    _prop(canvas, phase);
    _season(canvas, phase);
    // Gấu trúc (lưới 100 × 100) đặt giữa, hơi thấp.
    canvas.save();
    canvas.translate(21, 8);
    canvas.scale(.83);
    PandaPainter(_illustrationPanda, _moodFor(kind), t: t).paint(canvas, const Size(100, 100));
    canvas.restore();
    canvas.restore();
  }

  Paint get _line => Paint()
    ..color = _outline
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void _prop(Canvas canvas, double phase) {
    final bob = t == null ? 0.0 : math.sin(phase) * 1.5;
    switch (kind) {
      case PandaSceneKind.morning:
        // Mặt trời mọc phía trên bên phải.
        final c = Offset(98, 22 + bob);
        final sun = Paint()..color = const Color(0xFFFFC857);
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4 + phase * .1;
          canvas.drawLine(c + Offset(math.cos(a) * 11, math.sin(a) * 11), c + Offset(math.cos(a) * 15, math.sin(a) * 15),
              _line..color = const Color(0xFFF2A93B));
        }
        canvas.drawCircle(c, 8, sun);
        canvas.drawCircle(c, 8, _line);
      case PandaSceneKind.evening:
        // Trăng lưỡi liềm + sao.
        final c = Offset(98, 22 + bob);
        final moon = Path()
          ..addOval(Rect.fromCircle(center: c, radius: 9))
          ..fillType = PathFillType.evenOdd;
        final cut = Path()..addOval(Rect.fromCircle(center: c + const Offset(4, -3), radius: 8));
        final crescent = Path.combine(PathOperation.difference, moon, cut);
        canvas.drawPath(crescent, Paint()..color = const Color(0xFFFFE08A));
        canvas.drawPath(crescent, _line);
        _star(canvas, const Offset(24, 18), 3);
        _star(canvas, Offset(36, 30 - bob), 2);
      case PandaSceneKind.allDone:
        // Pháo lá tre.
        final r = math.Random(5);
        for (var i = 0; i < 10; i++) {
          final x = 20 + r.nextDouble() * 85;
          final y = 8 + r.nextDouble() * 30 + (t == null ? 0 : ((t! + i / 10) % 1) * 6);
          _leaf(canvas, Offset(x, y), 6, r.nextDouble() * math.pi, i.isEven ? mint : accent);
        }
      case PandaSceneKind.empty:
        // Hộp trống nhỏ bên cạnh.
        final box = RRect.fromRectAndRadius(const Rect.fromLTWH(92, 62, 22, 16), const Radius.circular(3));
        canvas.drawRRect(box, Paint()..color = const Color(0xFFF6E7D2));
        canvas.drawRRect(box, _line);
        canvas.drawLine(const Offset(92, 67), const Offset(114, 67), _line);
        _leaf(canvas, Offset(104, 56 + bob), 7, -.6, mint);
      case PandaSceneKind.error:
        // Bong bóng dấu "!" màu nhấn (không dùng đỏ: đây là minh hoạ, không phải lỗi dữ liệu).
        final c = Offset(100, 24 + bob);
        canvas.drawCircle(c, 10, Paint()..color = accent.withValues(alpha: .9));
        canvas.drawCircle(c, 10, _line);
        canvas.drawLine(c + const Offset(0, -5), c + const Offset(0, 1.5), _line..color = Colors.white..strokeWidth = 2.4);
        canvas.drawCircle(c + const Offset(0, 5), 1.3, Paint()..color = Colors.white);
      case PandaSceneKind.offline:
        // Đám mây có gạch chéo.
        final c = Offset(98, 24 + bob);
        Path oval(Offset o, double r) => Path()..addOval(Rect.fromCircle(center: c + o, radius: r));
        final cloud = Path.combine(
          PathOperation.union,
          Path.combine(PathOperation.union, oval(const Offset(-7, 2), 6), oval(const Offset(0, -2), 8)),
          Path.combine(PathOperation.union, oval(const Offset(8, 2), 6), Path()..addRect(Rect.fromLTRB(c.dx - 7, c.dy + 1, c.dx + 8, c.dy + 8))),
        );
        canvas.drawPath(cloud, Paint()..color = dark ? const Color(0xFFDAD7E6) : Colors.white);
        canvas.drawPath(cloud, _line);
        canvas.drawLine(c + const Offset(-10, -10), c + const Offset(12, 10), _line..color = accent..strokeWidth = 2.2);
    }
  }

  void _season(Canvas canvas, double phase) {
    switch (season) {
      case Season.none:
        return;
      case Season.tet:
        // Cành mai vàng bên trái.
        final branch = Path()
          ..moveTo(8, 70)
          ..quadraticBezierTo(16, 50, 30, 38);
        canvas.drawPath(branch, _line..color = const Color(0xFF7A5646)..strokeWidth = 2);
        for (final p in const [Offset(14, 56), Offset(22, 45), Offset(30, 38), Offset(12, 64)]) {
          _flower(canvas, p, const Color(0xFFFFCC33));
        }
      case Season.trungThu:
        // Đèn lồng ông sao treo.
        final sway = t == null ? 0.0 : math.sin(phase) * .12;
        canvas.save();
        canvas.translate(18, 6);
        canvas.rotate(sway);
        canvas.drawLine(Offset.zero, const Offset(0, 14), _line);
        _star(canvas, const Offset(0, 24), 9, fill: const Color(0xFFFF9F43));
        canvas.restore();
      case Season.noel:
        // Cây thông nhỏ + tuyết.
        final tree = Path()
          ..moveTo(16, 40)
          ..lineTo(6, 66)
          ..lineTo(26, 66)
          ..close();
        canvas.drawPath(tree, Paint()..color = const Color(0xFF2E9E63));
        canvas.drawPath(tree, _line);
        canvas.drawRect(const Rect.fromLTWH(13.5, 66, 5, 6), Paint()..color = const Color(0xFF7A5646));
        _star(canvas, const Offset(16, 39), 3, fill: const Color(0xFFFFCC33));
        final r = math.Random(9);
        for (var i = 0; i < 8; i++) {
          final y = (r.nextDouble() * 90 + (t ?? 0) * 90) % 90;
          canvas.drawCircle(Offset(r.nextDouble() * 125, y), 1.2, Paint()..color = dark ? Colors.white70 : const Color(0xFFB9C7E6));
        }
    }
  }

  void _leaf(Canvas canvas, Offset at, double len, double angle, Color color) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(angle);
    final p = Path()
      ..moveTo(-len / 2, 0)
      ..quadraticBezierTo(0, -len * .35, len / 2, 0)
      ..quadraticBezierTo(0, len * .35, -len / 2, 0);
    canvas.drawPath(p, Paint()..color = color);
    canvas.restore();
  }

  void _star(Canvas canvas, Offset c, double r, {Color fill = const Color(0xFFFFE08A)}) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r : r * .45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final pt = c + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
    }
    p.close();
    canvas.drawPath(p, Paint()..color = fill);
    canvas.drawPath(p, _line..strokeWidth = 1.2);
  }

  void _flower(Canvas canvas, Offset c, Color color) {
    for (var i = 0; i < 5; i++) {
      final a = i * 2 * math.pi / 5;
      canvas.drawCircle(c + Offset(math.cos(a) * 2.4, math.sin(a) * 2.4), 2, Paint()..color = color);
    }
    canvas.drawCircle(c, 1.2, Paint()..color = const Color(0xFFE38C2B));
  }

  @override
  bool shouldRepaint(PandaScenePainter old) =>
      old.t != t || old.kind != kind || old.season != season || old.blob != blob || old.accent != accent || old.dark != dark;
}
