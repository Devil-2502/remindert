import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/planner_models.dart';
import '../ui/theme.dart';
import 'format.dart';


/// Dải 7 ngày của tuần đang xem; chạm để chọn ngày. Dấu chấm = ngày có việc.
/// Dùng chung ngày đang chọn với màn Lịch.
class WeekStrip extends StatelessWidget {
  const WeekStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final selected = state.selectedDay;
    final week = startOfWeek(selected);
    final colors = context.colors;
    final prev = IconButton(
      tooltip: 'Tuần trước',
      icon: const Icon(Icons.chevron_left_rounded),
      onPressed: () => state.selectDay(selected.subtract(const Duration(days: 7))),
    );
    final next = IconButton(
      tooltip: 'Tuần sau',
      icon: const Icon(Icons.chevron_right_rounded),
      onPressed: () => state.selectDay(selected.add(const Duration(days: 7))),
    );
    final days = [
      for (var i = 0; i < 7; i++)
        Expanded(child: _Day(day: DateTime(week.year, week.month, week.day + i), selected: selected, colors: colors)),
    ];
    // Chữ lớn: đưa nút chuyển tuần lên một hàng riêng để 7 ngày đủ chỗ.
    final Widget inner;
    if (MediaQuery.textScalerOf(context).scale(1) >= 1.3) {
      final end = week.add(const Duration(days: 6));
      inner = Column(children: [
        Row(children: [
          prev,
          Expanded(
            child: Text('${week.day}/${week.month} – ${end.day}/${end.month}',
                textAlign: TextAlign.center, style: context.text.labelLarge),
          ),
          next,
        ]),
        Row(children: days),
      ]);
    } else {
      inner = Row(children: [prev, ...days, next]);
    }
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Gap.xs, horizontal: 2),
      decoration: BoxDecoration(
        color: dark ? colors.surfaceContainerLow : colors.surfaceContainerLowest.withValues(alpha: .88),
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: dark ? .45 : .55)),
        boxShadow: dark
            ? null
            : [BoxShadow(color: colors.primary.withValues(alpha: .05), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: inner,
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.selected, required this.colors});
  final DateTime day;
  final DateTime selected;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final isSel = isSameDay(day, selected);
    final isToday = isSameDay(day, state.now);
    final open = state.tasksOn(day).where((t) => !t.done).length;
    final fg = isSel ? colors.onPrimary : (isToday ? colors.primary : colors.onSurface);
    return Semantics(
      selected: isSel,
      button: true,
      label: '${formatLongDate(day)}${isToday ? ', hôm nay' : ''}'
          '${open > 0 ? ', $open việc' : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => state.selectDay(day),
        child: AnimatedContainer(
          duration: context.motion(),
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          padding: const EdgeInsets.symmetric(vertical: 4),
          constraints: const BoxConstraints(minHeight: 56),
          decoration: BoxDecoration(
            gradient: isSel
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colors.primary, Color.lerp(colors.primary, context.brand.accent, .22)!],
                  )
                : null,
            color: isSel ? null : (isToday ? colors.primary.withValues(alpha: .10) : Colors.transparent),
            borderRadius: BorderRadius.circular(Radii.md),
            boxShadow: isSel && !context.isDark
                ? [BoxShadow(color: colors.primary.withValues(alpha: .28), blurRadius: 8, offset: const Offset(0, 3))]
                : null,
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            FittedBox(
              child: Text(weekdayShort[day.weekday - 1],
                  style: context.text.labelSmall?.copyWith(color: isSel ? colors.onPrimary : context.status.subtle)),
            ),
            FittedBox(
              child: Text('${day.day}',
                  style: context.text.titleSmall?.copyWith(color: fg, fontWeight: isToday || isSel ? FontWeight.w700 : null)),
            ),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: open == 0 ? Colors.transparent : (isSel ? colors.onPrimary : colors.primary),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
