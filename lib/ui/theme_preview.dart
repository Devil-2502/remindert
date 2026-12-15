import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// 5.1: xem trước trực tiếp một chủ đề màu (thẻ "Tiếp theo", việc đã xong,
/// chip ưu tiên) ở cả sáng và tối, đặt cạnh nhau.
class ThemePreview extends StatelessWidget {
  const ThemePreview({super.key, required this.palette, this.season = Season.none});
  final AppPalette palette;
  final Season season;

  @override
  Widget build(BuildContext context) {
    Widget one(Brightness b) => Expanded(
          child: Theme(
            data: buildTheme(b, palette: palette, season: season),
            child: Builder(builder: (context) => const _Sample()),
          ),
        );
    return Semantics(
      label: 'Xem trước chủ đề ${palette.name}, sáng và tối',
      child: ExcludeSemantics(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Row(children: [one(Brightness.light), const SizedBox(width: Gap.sm), one(Brightness.dark)]),
        ),
      ),
    );
  }
}

class _Sample extends StatelessWidget {
  const _Sample();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final brand = context.brand;
    return Container(
      padding: const EdgeInsets.all(Gap.sm),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Radii.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.all(Gap.sm),
          decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(Radii.md)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TIẾP THEO · 10:20', style: context.text.labelSmall?.copyWith(color: c.onPrimary.withValues(alpha: .8))),
            Text('Ôn bài', maxLines: 1, style: context.text.titleSmall?.copyWith(color: c.onPrimary)),
          ]),
        ),
        const SizedBox(height: Gap.xs),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 6),
          decoration: BoxDecoration(color: c.surfaceContainerLow, borderRadius: BorderRadius.circular(Radii.md)),
          child: Row(children: [
            Icon(Icons.check_circle_rounded, size: 16, color: brand.mint),
            const SizedBox(width: 4),
            Expanded(child: Text('Đã xong', maxLines: 1, style: context.text.bodySmall?.copyWith(color: c.onSurface))),
            Container(width: 8, height: 8, decoration: BoxDecoration(color: brand.accent, shape: BoxShape.circle)),
          ]),
        ),
      ]),
    );
  }
}
