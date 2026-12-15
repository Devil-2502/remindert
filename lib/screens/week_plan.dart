import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/planner_extra.dart';
import '../data/planner_models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';
import 'task_tile.dart';

Future<void> openWeekPlan(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeekPlanScreen()));

const _dayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// Kế hoạch tuần: chọn các việc quan trọng, xếp vào từng ngày, xem tổng thời
/// lượng dự kiến và cảnh báo ngày quá tải. Không tự đổi lịch: mọi thay đổi
/// đều do người dùng bấm.
class WeekPlanScreen extends StatefulWidget {
  const WeekPlanScreen({super.key});
  @override
  State<WeekPlanScreen> createState() => _WeekPlanScreenState();
}

class _WeekPlanScreenState extends State<WeekPlanScreen> {
  DateTime? _week;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final week = _week ?? startOfWeek(state.now);
    final end = DateTime(week.year, week.month, week.day + 6);
    final important = state.weekImportant(week);
    final loads = state.weekLoads(week);
    final totalMin = loads.fold(0, (a, l) => a + l.minutes);
    final overloaded = loads.where((l) => l.overloaded).toList();
    final isThisWeek = isSameDay(week, startOfWeek(state.now));
    return Scaffold(
      appBar: AppBar(title: const Text('Kế hoạch tuần')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xl),
          children: [
            Row(children: [
              IconButton(
                tooltip: 'Tuần trước',
                onPressed: () => setState(() => _week = DateTime(week.year, week.month, week.day - 7)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '${isThisWeek ? 'Tuần này · ' : ''}${formatShortDate(week)} – ${formatShortDate(end)}',
                  textAlign: TextAlign.center,
                  style: context.text.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Tuần sau',
                onPressed: () => setState(() => _week = DateTime(week.year, week.month, week.day + 7)),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ]),
            Wrap(spacing: Gap.md, runSpacing: Gap.xs, children: [
              MetaItem(icon: Icons.timelapse_rounded, text: 'Dự kiến ${formatDuration(totalMin)} có khung giờ'),
              MetaItem(icon: Icons.star_rounded, text: '${important.where((t) => t.done).length}/${important.length} việc quan trọng xong'),
            ]),
            if (overloaded.isNotEmpty) ...[
              const SizedBox(height: Gap.md),
              InfoBanner(
                tone: Tone.warning,
                icon: Icons.warning_amber_rounded,
                title: 'Có ngày hơi nhiều việc',
                text: '${overloaded.map((l) => '${_dayShort[l.day.weekday - 1]} ${formatShortDate(l.day)}').join(', ')} '
                    'vượt ${formatDuration(overloadMinutes)} hoặc $overloadTasks việc. Thử dời bớt sang ngày nhẹ hơn nhé.',
              ),
            ],
            SectionHeader(
              'Việc quan trọng',
              count: important.isEmpty ? null : important.length,
              icon: Icons.star_rounded,
              trailing: TextButton(onPressed: () => _pickImportant(state, week), child: const Text('Chọn việc')),
            ),
            if (important.isEmpty)
              Text('Chọn vài việc quan trọng nhất của tuần, rồi xếp mỗi việc vào một ngày.',
                  style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
            for (final t in important) ...[
              TaskTile(task: t),
              if (!t.done)
                Padding(
                  padding: const EdgeInsets.only(left: Gap.md, bottom: Gap.sm),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      Text('Xếp vào: ', style: context.text.bodySmall),
                      for (final l in loads)
                        Padding(
                          padding: const EdgeInsets.only(right: Gap.xs),
                          child: ChoiceChip(
                            label: Text(_dayShort[l.day.weekday - 1]),
                            tooltip: 'Xếp "${t.title}" vào ${formatLongDate(l.day)}',
                            selected: (t.startAt ?? t.dueAt) != null && isSameDay(t.startAt ?? t.dueAt!, l.day),
                            onSelected: (_) => _assign(state, t, l.day),
                          ),
                        ),
                    ]),
                  ),
                ),
            ],
            const SectionHeader('Từng ngày', icon: Icons.view_week_rounded),
            for (final l in loads) _DayRow(load: l, today: isSameDay(l.day, state.now)),
          ],
        ),
      ),
    );
  }

  Future<void> _assign(AppState state, Task t, DateTime day) async {
    final messenger = ScaffoldMessenger.of(context);
    final r = await state.assignDay(t, day);
    final load = state.weekLoads(day).firstWhere((l) => isSameDay(l.day, day));
    showMessage(
      messenger,
      'Đã xếp "${t.title}" vào ${formatLongDate(day).toLowerCase()}.'
      '${load.overloaded ? ' Ngày này đang hơi nhiều việc.' : ''}'
      '${r?.ok == false ? ' Chưa đặt được lời nhắc.' : ''}',
      error: r?.ok == false,
    );
  }

  Future<void> _pickImportant(AppState state, DateTime week) async {
    final k = weekKeyOf(week);
    final candidates = state.open.toList()
      ..sort((a, b) => (a.startAt ?? a.dueAt ?? DateTime(9999)).compareTo(b.startAt ?? b.dueAt ?? DateTime(9999)));
    final picked = {for (final t in candidates) if (t.weekKey == k) t.id!};
    final before = {...picked};
    final ok = await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: .7,
          builder: (ctx, scroll) => Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
              child: Text('Việc quan trọng tuần này (${picked.length})', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            Expanded(
              child: candidates.isEmpty
                  ? const StateView(kind: StateKind.empty, title: 'Chưa có việc nào đang mở')
                  : ListView(controller: scroll, children: [
                      for (final t in candidates)
                        CheckboxListTile(
                          value: picked.contains(t.id),
                          title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: Text(t.dueAt == null ? 'Chưa đặt lịch' : formatDue(t.startAt ?? t.dueAt)),
                          onChanged: (v) => setSheet(() => v == true ? picked.add(t.id!) : picked.remove(t.id)),
                        ),
                    ]),
            ),
            Padding(
              padding: const EdgeInsets.all(Gap.lg),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xong')),
              ),
            ),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    for (final t in candidates) {
      final was = before.contains(t.id), now = picked.contains(t.id);
      if (was != now) await state.setWeekImportant(t, now, week: week);
    }
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.load, required this.today});
  final DayLoad load;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final l = load;
    final warn = l.overloaded;
    final ratio = (l.minutes / overloadMinutes).clamp(0.0, 1.0);
    final color = warn ? context.status.high : context.colors.primary;
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(value: ratio, minHeight: 10, color: color, backgroundColor: color.withValues(alpha: .12)),
    );
    final label = Text('${_dayShort[l.day.weekday - 1]} ${l.day.day}',
        style: context.text.titleSmall?.copyWith(color: today ? context.colors.primary : null));
    final info = Row(mainAxisSize: MainAxisSize.min, children: [
      if (warn) Icon(Icons.warning_amber_rounded, size: 18, color: color),
      Flexible(
        child: Text('${l.tasks} việc · ${formatDuration(l.minutes)}${warn ? ' · nhiều' : ''}',
            style: context.text.bodySmall?.copyWith(color: warn ? color : null)),
      ),
    ]);
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      // Chữ lớn: xếp dọc để không bị cắt.
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.xs),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [label, info, const SizedBox(height: 2), bar]),
      );
    }
    return Semantics(
      container: true,
      label: '${formatLongDate(l.day)}: ${l.tasks} việc, ${formatDuration(l.minutes)}${warn ? ', quá tải' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Gap.xs),
        child: Row(children: [
          SizedBox(
            width: 64,
            child: Text('${_dayShort[l.day.weekday - 1]} ${l.day.day}',
                style: context.text.titleSmall?.copyWith(color: today ? context.colors.primary : null)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: ratio, minHeight: 10, color: color, backgroundColor: color.withValues(alpha: .12)),
            ),
          ),
          const SizedBox(width: Gap.sm),
          SizedBox(
            width: 116,
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              if (warn) Icon(Icons.warning_amber_rounded, size: 18, color: color),
              Flexible(
                child: Text('${l.tasks} việc · ${formatDuration(l.minutes)}',
                    textAlign: TextAlign.end, style: context.text.bodySmall?.copyWith(color: warn ? color : null)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
