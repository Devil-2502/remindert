import 'package:material_ui/material_ui.dart';

import 'cat.dart' show CatMood;
import 'companion.dart' show companionOn;
import 'panda.dart';
import 'panda_scenes.dart' show illustrationPanda;
import 'theme.dart';

/// Kéo xuống để làm mới, với bé gấu trúc thò ra thay cho vòng quay (giơ tay
/// khi đã kéo đủ). Tắt nhân vật thì dùng vòng quay thường; giảm chuyển động
/// thì gấu đứng yên.
class PandaRefresh extends StatefulWidget {
  const PandaRefresh({super.key, required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<PandaRefresh> createState() => _PandaRefreshState();
}

class _PandaRefreshState extends State<PandaRefresh> with SingleTickerProviderStateMixin {
  RefreshIndicatorStatus? _status;
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  void _onStatus(RefreshIndicatorStatus? s) {
    if (!mounted) return;
    setState(() => _status = s);
    if (s == RefreshIndicatorStatus.refresh && context.effectsOn) {
      _bob.repeat(reverse: true);
    } else {
      _bob.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!companionOn(context)) {
      return RefreshIndicator(onRefresh: widget.onRefresh, child: widget.child);
    }
    final s = _status;
    final visible = s != null && s != RefreshIndicatorStatus.done && s != RefreshIndicatorStatus.canceled;
    final armed = s == RefreshIndicatorStatus.armed || s == RefreshIndicatorStatus.snap || s == RefreshIndicatorStatus.refresh;
    return Stack(children: [
      RefreshIndicator.noSpinner(onRefresh: widget.onRefresh, onStatusChange: _onStatus, child: widget.child),
      Positioned(
        top: 8,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: Semantics(
            liveRegion: true,
            label: s == RefreshIndicatorStatus.refresh ? 'Đang làm mới' : null,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, -1.4),
              duration: context.motion(Motion.normal),
              curve: Motion.bounce,
              child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: context.motion(Motion.fast),
                child: Center(
                  child: AnimatedBuilder(
                    animation: _bob,
                    builder: (_, child) => Transform.translate(offset: Offset(0, -6 * _bob.value), child: child),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: context.colors.surfaceContainerHigh,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: context.colors.shadow.withValues(alpha: .12), blurRadius: 8)],
                      ),
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          size: const Size.square(44),
                          painter: PandaPainter(illustrationPanda, armed ? CatMood.celebrate : CatMood.idle),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
