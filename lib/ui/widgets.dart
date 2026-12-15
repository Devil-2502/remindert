import 'package:material_ui/material_ui.dart';

import 'companion.dart';
import 'panda_scenes.dart';
import 'theme.dart';

/// Tiêu đề nhóm, ví dụ "Quá hạn · 2". Nếu có [onToggle] thì bấm để thu gọn /
/// mở rộng; vùng chạm cao 48.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    super.key,
    this.count,
    this.color,
    this.icon,
    this.collapsed,
    this.onToggle,
    this.trailing,
  });

  final String title;
  final int? count;
  final Color? color;
  final IconData? icon;
  final bool? collapsed;
  final VoidCallback? onToggle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.onSurfaceVariant;
    final label = count == null ? title : '$title · $count';
    // Màn hẹp + chữ lớn: nút bên phải xuống dòng riêng thay vì bị cắt.
    final stack = trailing != null && MediaQuery.textScalerOf(context).scale(1) > 1.3 && MediaQuery.sizeOf(context).width < 400;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: stack
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (icon != null) ...[Icon(icon, size: 18, color: c), const SizedBox(width: Gap.sm)],
                Expanded(child: Text(label, style: context.text.titleSmall?.copyWith(color: c, fontWeight: FontWeight.w700))),
              ]),
              trailing!,
            ])
          : Row(children: [
        if (icon != null) ...[Icon(icon, size: 18, color: c), const SizedBox(width: Gap.sm)],
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text(label,
                    style: context.text.titleSmall?.copyWith(color: c, fontWeight: FontWeight.w700)),
              ),
              if (collapsed != null) ...[
                const SizedBox(width: Gap.xs),
                AnimatedRotation(
                  turns: collapsed! ? 0 : 0.5,
                  duration: context.motion(),
                  child: Icon(Icons.expand_more_rounded, size: 20, color: c),
                ),
              ],
            ]),
          ),
        ),
        ?trailing,
      ]),
    );
    final semanticsLabel = collapsed == null
        ? label
        : '$label, ${collapsed! ? 'đang thu gọn, chạm để mở' : 'đang mở, chạm để thu gọn'}';
    return Padding(
      padding: const EdgeInsets.only(top: Gap.sm),
      child: Semantics(
        header: true,
        button: onToggle != null,
        label: semanticsLabel,
        excludeSemantics: trailing == null,
        child: onToggle == null
            ? row
            : InkWell(
                borderRadius: BorderRadius.circular(Radii.sm),
                onTap: onToggle,
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.xs), child: row),
              ),
      ),
    );
  }
}

enum StateKind { empty, noResults, error, success, offline }

/// Giao diện trạng thái thống nhất: rỗng, không có kết quả, lỗi, đã xong hết.
/// Luôn có lời hướng dẫn; có nút hành động khi phù hợp.
class StateView extends StatelessWidget {
  const StateView({
    super.key,
    required this.kind,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.icon,
    this.compact = false,
  });

  final StateKind kind;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (defIcon, tone) = switch (kind) {
      StateKind.empty => (Icons.inbox_rounded, colors.primary),
      StateKind.noResults => (Icons.search_off_rounded, colors.onSurfaceVariant),
      StateKind.error => (Icons.error_outline_rounded, colors.error),
      StateKind.success => (Icons.task_alt_rounded, context.status.done),
      StateKind.offline => (Icons.cloud_off_rounded, colors.onSurfaceVariant),
    };
    // 5.1: minh hoạ gấu trúc thống nhất (tắt nhân vật thì hiện biểu tượng).
    final scene = switch (kind) {
      StateKind.empty || StateKind.noResults => PandaSceneKind.empty,
      StateKind.error => PandaSceneKind.error,
      StateKind.success => PandaSceneKind.allDone,
      StateKind.offline => PandaSceneKind.offline,
    };
    return Semantics(
      liveRegion: kind == StateKind.error,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: Gap.xl, vertical: compact ? Gap.lg : 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            compact
                ? Icon(icon ?? defIcon, size: 32, color: tone)
                : companionOn(context) && kind != StateKind.noResults
                    ? PandaScene(kind: scene, size: 150)
                    : Spot(icon: icon ?? defIcon, tone: kind == StateKind.error ? Spot.error : (kind == StateKind.success ? Spot.mint : Spot.indigo)),
            const SizedBox(height: Gap.md),
            Text(title, textAlign: TextAlign.center, style: context.text.titleMedium),
            if (message != null) ...[
              const SizedBox(height: Gap.xs),
              Text(message!,
                  textAlign: TextAlign.center,
                  style: context.text.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Gap.lg),
              kind == StateKind.error
                  ? FilledButton.icon(onPressed: onAction, icon: const Icon(Icons.refresh_rounded), label: Text(actionLabel!))
                  : FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Minh hoạ thống nhất cho trạng thái rỗng, giới thiệu và hoàn thành:
/// các khối màu pastel (mint, đào, lavender) đặt chồng lên nhau và một biểu
/// tượng ở giữa. Chỉ để trang trí nên ẩn với trình đọc màn hình.
class Spot extends StatelessWidget {
  const Spot({super.key, required this.icon, this.tone = indigo, this.size = 112});
  static const indigo = 0, mint = 1, peach = 2, error = 3;
  final IconData icon;
  final int tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = context.colors;
    Color soft(Color c) => dark ? c.withValues(alpha: 0.22) : c.withValues(alpha: 0.35);
    final main = switch (tone) {
      mint => context.status.done,
      peach => const Color(0xFFB4541E),
      error => colors.error,
      _ => colors.primary,
    };
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(alignment: Alignment.center, children: [
          Positioned(left: 0, top: size * .08, child: _blob(size * .62, soft(accentLavender))),
          Positioned(right: 0, top: 0, child: _blob(size * .44, soft(accentPeach))),
          Positioned(right: size * .08, bottom: 0, child: _blob(size * .5, soft(accentMint))),
          Container(
            width: size * .5,
            height: size * .5,
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(size * .16),
              boxShadow: [BoxShadow(color: main.withValues(alpha: .18), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: Icon(icon, size: size * .26, color: main),
          ),
        ]),
      ),
    );
  }

  Widget _blob(double d, Color c) =>
      Container(width: d, height: d, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(d * .42)));
}

enum Tone { info, warning, error, success }

/// Hộp thông tin nằm trong trang (không biến mất), có biểu tượng và nút tuỳ chọn.
class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.tone, required this.text, this.icon, this.action, this.title});

  final Tone tone;
  final String? title;
  final String text;
  final IconData? icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (bg, fg, defIcon) = switch (tone) {
      Tone.info => (colors.secondaryContainer, colors.onSecondaryContainer, Icons.info_outline_rounded),
      Tone.warning => (colors.tertiaryContainer, colors.onTertiaryContainer, Icons.warning_amber_rounded),
      Tone.error => (colors.errorContainer, colors.onErrorContainer, Icons.error_outline_rounded),
      Tone.success => (colors.primaryContainer, colors.onPrimaryContainer, Icons.check_circle_outline_rounded),
    };
    return Semantics(
      container: true,
      liveRegion: tone == Tone.error,
      child: Container(
        padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.sm, Gap.md),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.md)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon ?? defIcon, size: 20, color: fg)),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null)
                Text(title!, style: context.text.titleSmall?.copyWith(color: fg, fontWeight: FontWeight.w700)),
              Text(text, style: context.text.bodyMedium?.copyWith(color: fg)),
              if (action != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Theme(
                    data: Theme.of(context).copyWith(
                      textButtonTheme: TextButtonThemeData(
                        style: TextButton.styleFrom(
                          foregroundColor: fg,
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
                        ),
                      ),
                    ),
                    child: action!,
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Biểu tượng nhỏ + chữ cho thông tin phụ của một việc.
class MetaItem extends StatelessWidget {
  const MetaItem({super.key, required this.icon, required this.text, this.color, this.strong = false});
  final IconData icon;
  final String text;
  final Color? color;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.status.subtle;
    final style = (strong ? context.text.bodyMedium : context.text.bodySmall)
        ?.copyWith(color: c, fontWeight: strong ? FontWeight.w600 : FontWeight.w400);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: strong ? 16 : 14, color: c),
      const SizedBox(width: Gap.xs),
      Flexible(child: Text(text, style: style, maxLines: 2, overflow: TextOverflow.ellipsis)),
    ]);
  }
}

/// Mở/thu gọn nội dung với chuyển động ngắn (tắt khi giảm chuyển động).
class Collapsible extends StatelessWidget {
  const Collapsible({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: context.motion(),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: open ? child : const SizedBox(width: double.infinity),
    );
  }
}

/// Nhóm cài đặt / chi tiết: tiêu đề nhỏ + các mục trên một nền chung.
/// 5.1: có thể kèm biểu tượng màu ở tiêu đề (cài đặt).
class Group extends StatelessWidget {
  const Group({super.key, required this.title, required this.children, this.icon, this.color});
  final String title;
  final List<Widget> children;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.primary;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.xl, Gap.xs, Gap.sm),
        child: Semantics(
          header: true,
          child: Row(children: [
            if (icon != null) ...[
              ExcludeSemantics(child: SettingsIcon(icon: icon!, color: c)),
              const SizedBox(width: Gap.sm),
            ],
            Expanded(
              child: Text(title,
                  style: context.text.titleSmall?.copyWith(
                      color: icon == null ? context.colors.primary : context.colors.onSurface, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
      Card(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
    ]);
  }
}

/// Ô vuông bo tròn có biểu tượng màu (nhóm cài đặt).
class SettingsIcon extends StatelessWidget {
  const SettingsIcon({super.key, required this.icon, required this.color, this.size = 28});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: dark ? color.withValues(alpha: .28) : color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Icon(icon, size: size * .62, color: dark ? Color.lerp(color, Colors.white, .45) : color),
    );
  }
}

/// Khung xương khi đang tải: vài thẻ xám nhạt, nhấp nháy nhẹ (đứng yên khi
/// giảm chuyển động). Trình đọc màn hình đọc "Đang tải".
class SkeletonList extends StatefulWidget {
  const SkeletonList({super.key, this.count = 5});
  final int count;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.effectsOn) {
      if (!_c.isAnimating) _c.repeat(reverse: true, count: 6); // Không lặp vô hạn.
    } else {
      _c.value = .5;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = context.colors.surfaceContainerHigh;
    Widget bar(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(color: base, borderRadius: BorderRadius.circular(8)),
        );
    return Semantics(
      label: 'Đang tải',
      liveRegion: true,
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) => Opacity(opacity: .55 + .45 * _c.value, child: child),
          child: ListView(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.all(Gap.page),
            children: [
              bar(180, 14),
              const SizedBox(height: Gap.sm),
              bar(240, 28),
              const SizedBox(height: Gap.lg),
              Container(height: 150, decoration: BoxDecoration(color: base, borderRadius: BorderRadius.circular(Radii.lg))),
              for (var i = 0; i < widget.count; i++) ...[
                const SizedBox(height: Gap.sm),
                Container(
                  height: 72,
                  padding: const EdgeInsets.all(Gap.md),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(Radii.lg),
                  ),
                  child: Row(children: [
                    Container(width: 28, height: 28, decoration: BoxDecoration(color: base, shape: BoxShape.circle)),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                        bar(double.infinity, 12),
                        const SizedBox(height: 8),
                        bar(90, 10),
                      ]),
                    ),
                  ]),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
