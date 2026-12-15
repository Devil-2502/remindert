import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'week_story.dart';

import '../app_state.dart';
import '../data/period_stats.dart';
import '../data/deep_stats.dart';
import '../ui/celebrate.dart' show CountUp;
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'format.dart';

/// Thống kê tuần / tháng: việc xong, phút tập trung, thói quen (tách ngày theo
/// lịch và ngày làm thêm), giờ hiệu quả nhất. Biểu đồ luôn có câu mô tả.
/// Không có chuỗi ngày, không có lời chê.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  StatsPeriod _period = StatsPeriod.week;
  int _offset = 0;

  static const _weekday = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  PeriodStats _compute(AppState s, int offset) {
    final (start, end) = periodRange(_period, s.now, offset: offset);
    return PeriodStats.compute(
      start: start,
      end: end,
      now: s.now,
      tasks: [...s.tasks, ...s.trash.where((t) => t.done)],
      habits: s.habits,
      habitLogs: s.habitLogs,
      focus: s.focusSessions,
    );
  }

  String get _name => switch ((_period, _offset)) {
        (StatsPeriod.week, 0) => 'tuần này',
        (StatsPeriod.week, -1) => 'tuần trước',
        (StatsPeriod.month, 0) => 'tháng này',
        (StatsPeriod.month, -1) => 'tháng trước',
        (StatsPeriod.week, _) => 'tuần đó',
        (StatsPeriod.month, _) => 'tháng đó',
      };

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final st = _compute(state, _offset);
    final prev = _compute(state, _offset - 1);
    final colors = context.colors;
    final last = DateTime(st.end.year, st.end.month, st.end.day - 1);
    final title = _period == StatsPeriod.week
        ? '${formatShortDate(st.start)} – ${formatShortDate(last)}'
        : 'Tháng ${st.start.month}/${st.start.year}';
    final rate = st.habitRate;

    return Scaffold(
      appBar: AppBar(title: const Text('Thống kê')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
        children: [
          SegmentedButton<StatsPeriod>(
            segments: const [
              ButtonSegment(value: StatsPeriod.week, label: Text('Tuần')),
              ButtonSegment(value: StatsPeriod.month, label: Text('Tháng')),
            ],
            selected: {_period},
            onSelectionChanged: (v) => setState(() {
              _period = v.first;
              _offset = 0;
            }),
          ),
          const SizedBox(height: Gap.sm),
          Row(children: [
            IconButton(
              tooltip: _period == StatsPeriod.week ? 'Tuần trước' : 'Tháng trước',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: _offset <= -12 ? null : () => setState(() => _offset--),
            ),
            Expanded(child: Text(title, textAlign: TextAlign.center, style: context.text.titleMedium)),
            IconButton(
              tooltip: _period == StatsPeriod.week ? 'Tuần sau' : 'Tháng sau',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: _offset >= 0 ? null : () => setState(() => _offset++),
            ),
          ]),
          if (_period == StatsPeriod.week) ...[
            const SizedBox(height: Gap.xs),
            FilledButton.tonalIcon(
              onPressed: () => openWeekStory(context, offset: _offset),
              icon: const Icon(Icons.auto_stories_rounded),
              label: const Text('Xem tổng kết dạng story'),
            ),
          ],
          const SizedBox(height: Gap.sm),
          LayoutBuilder(builder: (context, box) {
            final w = (box.maxWidth - Gap.sm) / 2;
            return Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              for (final tile in [
                _tile(context, '${st.tasksDone}', 'việc xong', Icons.check_circle_outline_rounded, colors.primary),
                _tile(context, formatMinutes(st.focusMin), 'tập trung', Icons.timer_outlined, context.brand.accent),
                _tile(context, rate == null ? '–' : '${(rate * 100).round()}%', 'thói quen theo lịch', Icons.spa_outlined, context.status.done),
                _tile(context, '${st.activeDays}', 'ngày có làm việc', Icons.event_available_outlined, colors.tertiary),
              ])
                SizedBox(width: w, child: tile),
            ]);
          }),
          SectionHeader('Việc xong mỗi ngày', icon: Icons.bar_chart_rounded),
          _Bars(stats: st, period: _period, weekday: _weekday, color: colors.primary, soft: colors.primaryContainer, now: state.now),
          const SizedBox(height: Gap.sm),
          Text(st.describeChart(_name), style: context.text.bodyMedium),
          if (st.habitScheduled > 0 || st.habitExtra > 0) ...[
            const SectionHeader('Thói quen', icon: Icons.spa_rounded),
            Text(
              'Theo lịch: ${st.habitDoneScheduled}/${st.habitScheduled} lượt đạt mục tiêu'
              '${st.habitExtra > 0 ? '. Làm thêm ngoài lịch: ${st.habitExtra} lượt (không tính vào tỉ lệ).' : '.'}',
              style: context.text.bodyMedium,
            ),
            if (rate != null) ...[
              const SizedBox(height: Gap.sm),
              Semantics(
                label: 'Tỉ lệ thói quen theo lịch ${(rate * 100).round()} phần trăm',
                excludeSemantics: true,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.sm),
                  child: LinearProgressIndicator(value: rate, minHeight: 10),
                ),
              ),
            ],
          ],
          const SectionHeader('Giờ hiệu quả', icon: Icons.schedule_rounded),
          Text(
            st.bestHour == null
                ? 'Chưa đủ dữ liệu. Khi bạn đánh dấu xong vài việc, app sẽ cho biết giờ bạn làm tốt nhất.'
                : 'Bạn hoàn thành nhiều việc nhất vào khoảng ${st.bestHour}–${st.bestHour! + 1} giờ.',
            style: context.text.bodyMedium,
          ),
          ..._deep(context, state, st),
          const SectionHeader('Nhận xét', icon: Icons.favorite_outline_rounded),
          for (final c in st.comments(prev, _name))
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.xs),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: Gap.sm),
                  child: Icon(Icons.eco_rounded, size: 18, color: context.status.done),
                ),
                Expanded(child: Text(c, style: context.text.bodyMedium)),
              ]),
            ),
        ],
      ),
    );
  }

  /// 5.4: thống kê sâu: đúng hạn, theo nhãn, giờ theo thứ, bản đồ 6 tháng.
  List<Widget> _deep(BuildContext context, AppState state, PeriodStats st) {
    final all = [...state.tasks, ...state.trash.where((t) => t.done)];
    final onTime = onTimeRate(all, st.start, st.end);
    final tags = doneByTag(all, st.start, st.end);
    final matrix = hourByWeekday(all, state.now);
    final heat = buildHeatmap(all, state.focusSessions, state.now);
    final colors = context.colors;
    return [
      const SizedBox(height: Gap.md),
      Text('Ba tháng gần đây, theo thứ và giờ', style: context.text.titleSmall),
      const SizedBox(height: Gap.xs),
      HourMatrix(matrix: matrix, color: colors.primary),
      const SizedBox(height: Gap.xs),
      Text(describeBestSlot(bestSlot(matrix)), style: context.text.bodyMedium),
      if (onTime != null) ...[
        const SectionHeader('Đúng hạn', icon: Icons.flag_rounded),
        Text(
          '${onTime.onTime}/${onTime.withDue} việc có hạn được xong đúng hạn trong $_name '
          '(${(onTime.onTime * 100 / onTime.withDue).round()}%).',
          style: context.text.bodyMedium,
        ),
        const SizedBox(height: Gap.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.sm),
          child: LinearProgressIndicator(value: onTime.onTime / onTime.withDue, minHeight: 10),
        ),
      ],
      if (tags.isNotEmpty) ...[
        const SectionHeader('Theo nhãn', icon: Icons.sell_rounded),
        for (final (name, n) in tags)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: Semantics(
              label: '$name: $n việc',
              excludeSemantics: true,
              child: Row(children: [
                SizedBox(width: 110, child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.sm),
                    child: LinearProgressIndicator(value: n / tags.first.$2, minHeight: 10),
                  ),
                ),
                SizedBox(width: 36, child: Text('$n', textAlign: TextAlign.end, style: context.text.bodySmall)),
              ]),
            ),
          ),
      ],
      const SectionHeader('Nhìn lại 6 tháng', icon: Icons.grid_view_rounded),
      HeatmapView(heat: heat, color: colors.primary, empty: colors.surfaceContainerHigh, now: state.now),
      const SizedBox(height: Gap.xs),
      Text(
        heat.activeDays == 0
            ? 'Mỗi ô là một ngày. Ô đậm hơn là ngày bạn xong nhiều việc hơn.'
            : 'Bạn có làm việc vào ${heat.activeDays} ngày trong 26 tuần qua. Ô đậm hơn là ngày xong nhiều việc hơn.',
        style: context.text.bodyMedium,
      ),
    ];
  }

  Widget _tile(BuildContext context, String value, String label, IconData icon, Color tint) {
    final dark = context.isDark;
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: context.colors.outlineVariant.withValues(alpha: dark ? .32 : .48)),
        boxShadow: dark ? null : [BoxShadow(color: tint.withValues(alpha: .06), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Semantics(
        label: '$value $label',
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: dark ? .22 : .14),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 20, color: tint),
          ),
          const SizedBox(height: Gap.sm),
          // 5.1: số đếm tăng dần (đứng yên khi giảm chuyển động).
          if (int.tryParse(value) case final n?)
            CountUp(n, style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800))
          else
            Text(value, style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          Text(label, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
        ]),
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  const _Bars({
    required this.stats,
    required this.period,
    required this.weekday,
    required this.color,
    required this.soft,
    required this.now,
  });
  final PeriodStats stats;
  final StatsPeriod period;
  final List<String> weekday;
  final Color color;
  final Color soft;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final values = stats.donePerDay;
    final maxV = math.max(1, values.fold(0, math.max));
    final week = period == StatsPeriod.week;
    return ExcludeSemantics(
      child: SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Builder(builder: (context) {
                final d = DateTime(stats.start.year, stats.start.month, stats.start.day + i);
                final isToday = d.year == now.year && d.month == now.month && d.day == now.day;
                final showLabel = week || d.day == 1 || d.day % 7 == 0;
                return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (week && values[i] > 0)
                    SizedBox(height: 16, child: FittedBox(child: Text('${values[i]}', style: context.text.labelSmall))),
                  Container(
                    height: 100 * values[i] / maxV + 2,
                    margin: EdgeInsets.symmetric(horizontal: week ? 6 : 1),
                    decoration: BoxDecoration(color: isToday ? color : soft, borderRadius: BorderRadius.circular(week ? 6 : 2)),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 18,
                    child: showLabel
                        ? FittedBox(child: Text(week ? weekday[i] : '${d.day}', style: context.text.labelSmall))
                        : null,
                  ),
                ]);
              }),
            ),
        ]),
      ),
    );
  }
}


/// 5.4: lưới 7 thứ × 24 giờ, ô đậm = nhiều việc xong vào giờ đó.
class HourMatrix extends StatelessWidget {
  const HourMatrix({super.key, required this.matrix, required this.color});
  final List<List<int>> matrix;
  final Color color;

  static const _short = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  @override
  Widget build(BuildContext context) {
    final maxV = math.max(1, matrix.expand((r) => r).fold(0, math.max));
    final empty = context.colors.surfaceContainerHigh;
    return ExcludeSemantics(
      child: LayoutBuilder(builder: (context, box) {
        const labelW = 28.0;
        final cell = ((box.maxWidth - labelW) / 24).clamp(6.0, 18.0);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var d = 0; d < 7; d++)
            Row(children: [
              SizedBox(width: labelW, child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text(_short[d], style: context.text.labelSmall))),
              for (var h = 0; h < 24; h++)
                Container(
                  width: cell - 1.5,
                  height: cell - 1.5,
                  margin: const EdgeInsets.all(.75),
                  decoration: BoxDecoration(
                    color: matrix[d][h] == 0 ? empty : Color.lerp(color.withValues(alpha: .25), color, matrix[d][h] / maxV),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
            ]),
          Row(children: [
            const SizedBox(width: labelW),
            for (final h in const [0, 6, 12, 18])
              SizedBox(
                width: cell * 6,
                child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text('${h}h', style: context.text.labelSmall)),
              ),
          ]),
        ]);
      }),
    );
  }
}

/// 5.4: bản đồ ngày (26 tuần × 7 ngày), cuộn ngang khi màn hẹp, mặc định ở tuần mới nhất.
class HeatmapView extends StatelessWidget {
  const HeatmapView({super.key, required this.heat, required this.color, required this.empty, required this.now});
  final Heatmap heat;
  final Color color;
  final Color empty;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    const cell = 14.0;
    final today = DateTime(now.year, now.month, now.day);
    return Semantics(
      label: 'Bản đồ 26 tuần: ${heat.activeDays} ngày có làm việc',
      excludeSemantics: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var w = 0; w < heat.weeks; w++)
            Column(children: [
              SizedBox(
                height: 16,
                width: cell,
                child: heat.dayOf(w, 0).day <= 7
                    ? OverflowBox(
                        maxWidth: 40,
                        alignment: Alignment.centerLeft,
                        child: Text('T${heat.dayOf(w, 0).month}', style: context.text.labelSmall),
                      )
                    : null,
              ),
              for (var d = 0; d < 7; d++)
                Builder(builder: (context) {
                  final day = heat.dayOf(w, d);
                  final future = day.isAfter(today);
                  final lv = heat.level(heat.at(w, d));
                  return Container(
                    width: cell - 3,
                    height: cell - 3,
                    margin: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      color: future ? Colors.transparent : (lv == 0 ? empty : color.withValues(alpha: .25 + .1875 * lv)),
                      borderRadius: BorderRadius.circular(3),
                      border: day == today ? Border.all(color: color, width: 1.5) : null,
                    ),
                  );
                }),
            ]),
        ]),
      ),
    );
  }
}
