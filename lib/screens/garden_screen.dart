import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/planner_extra.dart';
import '../ui/plant.dart';
import '../ui/theme.dart';
import 'companion_corner.dart';
import 'focus_screen.dart';
import 'format.dart';

/// Mở Góc đồng hành ở tab Vườn cây.
Future<void> openGarden(BuildContext context) => openCompanionCorner(context, tab: CornerTab.garden);

/// Khu vườn (màn riêng, giữ để tương thích). Nội dung chính ở [GardenView].
class GardenScreen extends StatelessWidget {
  const GardenScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Vườn cây')),
        body: const SafeArea(top: false, child: GardenView()),
      );
}

/// Khu vườn tập trung: mỗi phút tập trung giúp cây đang trồng lớn lên.
/// Cây không bao giờ héo hay bị xoá khi nghỉ; không khoá tính năng nào.
class GardenView extends StatelessWidget {
  const GardenView({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final current = state.currentPlant;
    final grown = state.grownPlants.reversed.toList();
    final kind = current?.kind ?? state.gardenKind;
    final growth = current?.progress ?? 0;
    final stage = current?.stage ?? 0;
    final left = current == null ? plantGoalMinutes : current.goalMin - current.grownMin;
    return ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
          children: [
            if (!state.showGarden)
              Card(
                child: SwitchListTile(
                  title: const Text('Bật vườn cây'),
                  subtitle: const Text('Đang tắt: phiên tập trung không làm cây lớn. Cây đã trồng vẫn được giữ.'),
                  value: state.showGarden,
                  onChanged: state.setShowGarden,
                ),
              ),
            const SizedBox(height: Gap.sm),
            // Khung Soft Bento trưng bày cây 3D + tiến độ lớn lên.
            Container(
              padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, Gap.lg),
              decoration: BoxDecoration(
                color: context.isDark ? context.colors.surfaceContainerLow : context.colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(Radii.xl),
                border: Border.all(
                  color: context.colors.outlineVariant.withValues(alpha: context.isDark ? .38 : .55),
                ),
                boxShadow: context.isDark
                    ? null
                    : [BoxShadow(color: context.colors.shadow.withValues(alpha: .05), blurRadius: 16, offset: const Offset(0, 6))],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Plant(
                      kind: kind,
                      growth: growth,
                      size: 184,
                      semanticLabel: '${plantKind(kind).name}, ${plantStageNames[stage]}',
                    ),
                  ),
                  const SizedBox(height: Gap.xs),
                  Text(plantKind(kind).name, textAlign: TextAlign.center, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: Gap.xs),
                  Text(
                    current == null
                        ? 'Bắt đầu một phiên tập trung để gieo hạt.'
                        : '${plantStageNames[stage]} · còn ${formatDuration(left)} tập trung để ra hoa',
                    textAlign: TextAlign.center,
                    style: context.text.bodyMedium?.copyWith(color: context.status.subtle),
                  ),
                  const SizedBox(height: Gap.md),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(value: growth, minHeight: 10, semanticsLabel: 'Cây đang lớn'),
                  ),
                  const SizedBox(height: Gap.sm),
                  Text(
                    'Cây không bao giờ héo. Nghỉ bao lâu cũng được, cây vẫn chờ bạn.',
                    textAlign: TextAlign.center,
                    style: context.text.bodySmall?.copyWith(color: context.status.subtle),
                  ),
                  const SizedBox(height: Gap.md),
                  Center(
                    child: FilledButton.icon(
                      onPressed: () => openFocus(context),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Tập trung để cây lớn'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Gap.xl),
            Text('Loại cây cho lần gieo tới', style: context.text.titleMedium),
            const SizedBox(height: Gap.sm),
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              for (final k in plantKinds)
                ChoiceChip(
                  avatar: Stack(
                    alignment: Alignment.center,
                    children: [
                      Opacity(
                        opacity: state.unlocked(k) ? 1.0 : 0.45,
                        child: Plant(kind: k.id, growth: 1.0, size: 26),
                      ),
                      if (!state.unlocked(k))
                        Icon(Icons.lock_rounded, size: 12, color: context.colors.onSurfaceVariant),
                    ],
                  ),
                  label: Text(state.unlocked(k) ? k.name : '${k.name} (sau ${k.unlockAt} cây)'),
                  selected: state.gardenKind == k.id,
                  onSelected: state.unlocked(k) ? (_) => state.setGardenKind(k.id) : null,
                ),
            ]),
            if (current != null && current.kind != state.gardenKind)
              Padding(
                padding: const EdgeInsets.only(top: Gap.xs),
                child: Text('Cây đang trồng giữ nguyên; loại mới dùng cho cây kế tiếp.',
                    style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
              ),
            const SizedBox(height: Gap.xl),
            Text('Cây đã ra hoa · ${grown.length}', style: context.text.titleMedium),
            const SizedBox(height: Gap.sm),
            if (grown.isEmpty)
              Text('Chưa có cây nào. Khoảng 5 phiên 25 phút là một cây ra hoa.',
                  style: context.text.bodyMedium?.copyWith(color: context.status.subtle))
            else
              Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
                for (final p in grown)
                  Container(
                    width: 96,
                    padding: const EdgeInsets.all(Gap.sm),
                    decoration: BoxDecoration(
                      color: context.isDark ? context.colors.surfaceContainerLow : context.colors.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(Radii.lg),
                      border: Border.all(
                        color: context.colors.outlineVariant.withValues(alpha: context.isDark ? .38 : .52),
                      ),
                    ),
                    child: Column(children: [
                      Plant(kind: p.kind, growth: 1, size: 64, semanticLabel: plantKind(p.kind).name),
                      Text(formatShortDate(p.completedAt!), style: context.text.bodySmall, textAlign: TextAlign.center),
                    ]),
                  ),
              ]),
          ],
    );
  }
}
