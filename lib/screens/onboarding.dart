import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ui/decor.dart';
import '../ui/panda_scenes.dart';
import '../ui/theme.dart';
import 'companion_corner.dart';
import 'quick_add.dart';

/// 5.1: hướng dẫn đầu 3 bước, có "Bỏ qua" ở mọi bước. Không hỏi quyền ở đây.
/// Bước cuối cho chọn thêm dữ liệu mẫu (xoá được bằng một chạm sau đó).
class Onboarding extends StatefulWidget {
  const Onboarding({super.key, this.onDone});

  /// Gọi khi xong / bỏ qua (mở lại từ Cài đặt thì đóng trang).
  final VoidCallback? onDone;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  final _pages = PageController();
  int _page = 0;
  bool _sample = false;
  bool _busy = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int i) {
    final d = context.motion(Motion.normal);
    if (d == Duration.zero) {
      _pages.jumpToPage(i);
    } else {
      _pages.animateToPage(i, duration: d, curve: Motion.enter);
    }
  }

  Future<void> _finish({bool addFirst = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final state = context.read<AppState>();
    if (_sample && state.sampleIds.isEmpty) await state.addSampleData();
    final saving = state.finishOnboarding();
    widget.onDone?.call();
    await saving;
    if (addFirst && mounted) await showQuickAdd(context);
  }

  @override
  Widget build(BuildContext context) {
    final steps = [
      _Step(
        art: Semantics(
          label: 'Gấu trúc vẫy tay chào',
          image: true,
          child: Image.asset(
            'assets/pets_3d/panda_idle.webp',
            width: 172,
            height: 172,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            frameBuilder: (_, child, frame, sync) =>
                sync || frame != null ? child : const PandaScene(kind: PandaSceneKind.morning, size: 150),
            errorBuilder: (_, _, _) => const PandaScene(kind: PandaSceneKind.morning, size: 150),
          ),
        ),
        title: 'Chào bạn!',
        body:
            'ReminderT giúp bạn thấy ngay ngày của mình và xong việc chỉ bằng một chạm. '
            'Mọi dữ liệu nằm trên máy này, không cần tài khoản.',
        extra: Wrap(
          alignment: WrapAlignment.center,
          spacing: Gap.xs,
          runSpacing: Gap.xs,
          children: const [
            _FeaturePill(icon: Icons.bolt_rounded, label: 'Thêm việc siêu nhanh'),
            _FeaturePill(icon: Icons.notifications_active_rounded, label: 'Nhắc chuẩn giờ'),
            _FeaturePill(icon: Icons.pets_rounded, label: 'Bạn đồng hành 3D'),
          ],
        ),
      ),
      const _Step(
        art: _ParseDemo(),
        title: 'Gõ như nói chuyện',
        body:
            'Viết "họp nhóm 3 giờ chiều mai" là app tự hiểu ngày giờ. '
            'Vuốt phải để xong, vuốt trái để hoãn.',
      ),
      _Step(
        art: const PandaScene(kind: PandaSceneKind.allDone, size: 96, semanticLabel: 'Gấu trúc vui vẻ'),
        title: 'Theo cách của bạn',
        body: 'Chọn bạn đồng hành nếu thích (đổi lại được trong Cài đặt).',
        extra: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Thêm dữ liệu mẫu để xem thử'),
              subtitle: const Text('Vài việc, hai ghi chú và một thói quen. Xoá bằng một chạm khi không cần nữa.'),
              value: _sample,
              onChanged: (v) => setState(() => _sample = v),
            ),
            const SizedBox(height: Gap.sm),
            const CompanionChooser(compact: true),
          ],
        ),
      ),
    ];
    final last = _page == steps.length - 1;
    return Stack(
      children: [
        const Positioned(top: 0, left: 0, right: 0, child: LeafBackdrop(height: 260, hour: 9)),
        SafeArea(
          child: Column(
            children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.sm, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: 'Bước ${_page + 1} trên ${steps.length}',
                    child: Row(
                      children: [
                        for (var i = 0; i < steps.length; i++)
                          AnimatedContainer(
                            duration: context.motion(Motion.fast),
                            margin: const EdgeInsets.only(right: 6),
                            width: i == _page ? 22 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == _page ? context.colors.primary : context.colors.outlineVariant,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  height: 48,
                  child: last ? null : TextButton(onPressed: _busy ? null : () => _finish(), child: const Text('Bỏ qua')),
                ),
              ],
            ),
          ),
          Expanded(
            child: PageView(controller: _pages, onPageChanged: (i) => setState(() => _page = i), children: steps),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.md),
            child: last
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _finish(addFirst: true),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text('Thêm việc đầu tiên'),
                      ),
                      TextButton(onPressed: _busy ? null : () => _finish(), child: const Text('Vào app')),
                    ],
                  )
                : OverflowBar(
                    alignment: MainAxisAlignment.spaceBetween,
                    overflowAlignment: OverflowBarAlignment.end,
                    children: [
                      if (_page > 0) TextButton(onPressed: () => _go(_page - 1), child: const Text('Quay lại')) else const SizedBox(),
                      FilledButton(onPressed: () => _go(_page + 1), child: const Text('Tiếp')),
                    ],
                  ),
          ),
        ],
      ),
    ),
      ],
    );
  }
}

class _FeaturePill extends StatelessWidget {
  const _FeaturePill({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c.outlineVariant.withValues(alpha: .5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: c.primary),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.art, required this.title, required this.body, this.extra});
  final Widget art;
  final String title;
  final String body;
  final Widget? extra;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.md),
    children: [
      Center(child: art),
      const SizedBox(height: Gap.lg),
      Text(
        title,
        textAlign: TextAlign.center,
        style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: Gap.sm),
      Text(
        body,
        textAlign: TextAlign.center,
        style: context.text.bodyLarge?.copyWith(color: context.status.subtle),
      ),
      if (extra != null) ...[const SizedBox(height: Gap.lg), extra!],
    ],
  );
}

/// Minh hoạ tĩnh: câu gõ vào và việc app hiểu ra.
class _ParseDemo extends StatelessWidget {
  const _ParseDemo();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: 'Ví dụ: gõ họp nhóm 3 giờ chiều mai, app tạo việc Họp nhóm lúc 15:00 ngày mai',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
              decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(Radii.lg)),
              child: Row(
                children: [
                  Icon(Icons.edit_rounded, size: 18, color: c.onSurfaceVariant),
                  const SizedBox(width: Gap.sm),
                  Expanded(child: Text('họp nhóm 3 giờ chiều mai', style: context.text.bodyLarge)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Gap.xs),
              child: Icon(Icons.arrow_downward_rounded, color: c.primary),
            ),
            Container(
              padding: const EdgeInsets.all(Gap.md),
              decoration: BoxDecoration(color: c.primaryContainer, borderRadius: BorderRadius.circular(Radii.lg)),
              child: Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(Icons.radio_button_unchecked_rounded, color: c.onPrimaryContainer),
                  Text('Họp nhóm', style: context.text.titleMedium?.copyWith(color: c.onPrimaryContainer)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 4),
                    decoration: BoxDecoration(color: c.primary, borderRadius: BorderRadius.circular(99)),
                    child: Text('Mai 15:00', style: context.text.labelMedium?.copyWith(color: c.onPrimary)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mở lại hướng dẫn từ Cài đặt.
Future<void> openOnboarding(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (ctx) => Scaffold(body: Onboarding(onDone: () => Navigator.of(ctx).pop())),
  ),
);
