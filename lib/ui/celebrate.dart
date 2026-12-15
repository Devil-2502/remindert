import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Mưa lá tre ngắn (khoảng 1,4 giây) khi xong hết việc hôm nay hoặc đạt cột mốc.
/// Phủ lên màn hình, không chặn chạm, tự gỡ. Không chạy khi giảm chuyển động / tắt hiệu ứng.
void showLeafConfetti(BuildContext context) {
  if (!context.effectsOn) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final colors = [context.brand.mint, context.brand.leaf.withValues(alpha: 1), context.colors.primary, context.brand.accent];
  late OverlayEntry entry;
  entry = OverlayEntry(builder: (_) => IgnorePointer(child: LeafConfetti(colors: colors, onDone: () => entry.remove())));
  overlay.insert(entry);
}

/// Hiệu ứng thưởng gọn khi hoàn thành việc: nhãn "+1 ☀" cùng tia sáng pastel
/// bay nhẹ lên rồi tan (tự gỡ sau ~950ms, không chặn chạm, tắt khi effectsOn = false).
void showSeedPop(BuildContext context, {int seeds = 1}) {
  if (!context.effectsOn || seeds <= 0) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final colors = [
    context.brand.mint,
    context.colors.primary,
    const Color(0xFFFFCA64),
    context.brand.accent,
  ];
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: _SeedPopOverlay(
        seeds: seeds,
        colors: colors,
        onDone: () => entry.remove(),
      ),
    ),
  );
  overlay.insert(entry);
}

class _SeedPopOverlay extends StatefulWidget {
  const _SeedPopOverlay({required this.seeds, required this.colors, required this.onDone});
  final int seeds;
  final List<Color> colors;
  final VoidCallback onDone;

  @override
  State<_SeedPopOverlay> createState() => _SeedPopOverlayState();
}

class _SeedPopOverlayState extends State<_SeedPopOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 950))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.only(top: 56, right: Gap.page),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) {
              final t = _c.value;
              final slide = Curves.easeOutCubic.transform(t);
              final scale = t < .25 ? Curves.easeOutBack.transform(t / .25) : 1.0;
              final opacity = t > .68 ? ((1 - t) / .32).clamp(0.0, 1.0) : 1.0;
              return Transform.translate(
                offset: Offset(0, -28 * slide),
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        for (var i = 0; i < 6; i++)
                          () {
                            final ang = (i * math.pi / 3) - math.pi / 6;
                            final dist = 26 * Curves.easeOut.transform(t);
                            return Transform.translate(
                              offset: Offset(math.cos(ang) * dist, math.sin(ang) * dist),
                              child: Container(
                                width: 6 * (1 - t * .5),
                                height: 6 * (1 - t * .5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: widget.colors[i % widget.colors.length].withValues(alpha: .85 * opacity),
                                ),
                              ),
                            );
                          }(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: c.surfaceContainerLowest.withValues(alpha: .95),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: const Color(0xFFFFC14D).withValues(alpha: .65)),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFFFB74D).withValues(alpha: .25),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Text(
                              '+${widget.seeds}',
                              style: context.text.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: c.primary),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.wb_sunny_rounded, size: 16, color: Color(0xFFF5A623)),
                          ]),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class LeafConfetti extends StatefulWidget {
  const LeafConfetti({super.key, required this.colors, this.onDone, this.count = 28, this.seed = 7});
  final List<Color> colors;
  final VoidCallback? onDone;
  final int count;
  final int seed;

  @override
  State<LeafConfetti> createState() => _LeafConfettiState();
}

class _LeafConfettiState extends State<LeafConfetti> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone?.call();
    })
    ..forward();
  late final List<_Leaf> _leaves = () {
    final r = math.Random(widget.seed);
    return [
      for (var i = 0; i < widget.count; i++)
        _Leaf(
          x: r.nextDouble(),
          delay: r.nextDouble() * .35,
          drift: (r.nextDouble() - .5) * .25,
          spin: (r.nextDouble() - .5) * 6,
          size: 10 + r.nextDouble() * 10,
          color: widget.colors[i % widget.colors.length],
        ),
    ];
  }();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(size: Size.infinite, painter: _LeafPainter(_leaves, _c.value)),
          ),
        ),
      );
}

class _Leaf {
  final double x, delay, drift, spin, size;
  final Color color;
  const _Leaf({required this.x, required this.delay, required this.drift, required this.spin, required this.size, required this.color});
}

class _LeafPainter extends CustomPainter {
  _LeafPainter(this.leaves, this.t);
  final List<_Leaf> leaves;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    for (final l in leaves) {
      final p = ((t - l.delay) / (1 - l.delay)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final y = -20 + Curves.easeIn.transform(p) * (size.height * .75);
      final x = (l.x + l.drift * p + math.sin(p * math.pi * 3 + l.x * 10) * .02) * size.width;
      final fade = p > .8 ? (1 - p) / .2 : 1.0;
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(l.spin * p);
      final path = Path()
        ..moveTo(0, -l.size / 2)
        ..quadraticBezierTo(l.size * .42, 0, 0, l.size / 2)
        ..quadraticBezierTo(-l.size * .42, 0, 0, -l.size / 2);
      canvas.drawPath(path, Paint()..color = l.color.withValues(alpha: .9 * fade));
      canvas.drawLine(Offset(0, -l.size / 2), Offset(0, l.size / 2),
          Paint()
            ..color = Colors.white.withValues(alpha: .5 * fade)
            ..strokeWidth = 1);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LeafPainter old) => old.t != t;
}

/// Đếm số tăng dần (thống kê, tiến độ). Giảm chuyển động thì hiện số ngay.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, this.style, this.format, this.semanticsLabel});
  final int value;
  final TextStyle? style;
  final String Function(int)? format;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final f = format ?? (int v) => '$v';
    return Semantics(
      label: semanticsLabel ?? f(value),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: context.motion(Motion.slow * 2),
        curve: Motion.enter,
        builder: (_, v, _) => Text(f(v.round()), style: style),
      ),
    );
  }
}
