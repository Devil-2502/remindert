import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import 'countdown_screen.dart';
import '../data/countdown.dart';
import '../data/lunar.dart';
import '../ui/app_background.dart';
import '../ui/decor.dart';
import '../ui/panda_refresh.dart';
import '../ui/icons.dart';
import 'settings_screen.dart' show editTodaySections;
import '../data/models.dart';
import '../data/planner_models.dart' show Habit, dayKey;
import '../ui/cat.dart';
import '../ui/celebrate.dart';
import '../ui/companion.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'companion_corner.dart';
import 'day_review.dart';
import 'feedback.dart';
import 'focus_screen.dart';
import 'format.dart';
import 'habits_screen.dart';
import 'note_editor.dart';
import 'onboarding.dart';
import 'week_story.dart' show openWeekStory;
import 'pickers.dart';
import 'quick_add.dart';
import 'task_actions.dart';
import 'task_editor.dart';
import 'task_tile.dart';
import 'week_strip.dart';
import 'reminder_check.dart';

String greeting(DateTime now) {
  final h = now.hour;
  if (h < 11) return 'Chào buổi sáng';
  if (h < 13) return 'Chào buổi trưa';
  if (h < 18) return 'Chào buổi chiều';
  return 'Chào buổi tối';
}

const progressExplanation =
    'Tiến độ tính trên các việc của hôm nay: việc có hạn trong hôm nay, cộng các việc quá hạn '
    '(còn tồn hoặc đã xử lý trong hôm nay). "Còn lại" là những việc trong số đó chưa xong. '
    'Lần lặp bị bỏ qua không được tính.';

/// Màn Hôm nay: lời chào + tiến độ (gọn), dải tuần, việc tiếp theo, quá hạn,
/// hôm nay, thói quen và ghi chú ghim (bật/tắt trong Cài đặt).
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  bool _overdueOpen = true;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.loading) return const SkeletonList();
    if (state.loadError != null && state.tasks.isEmpty && state.notes.isEmpty) {
      return Center(
        child: StateView(
          kind: StateKind.error,
          title: 'Không tải được dữ liệu',
          message: 'Dữ liệu của bạn vẫn nằm trong máy. Hãy thử lại; nếu vẫn lỗi, khởi động lại app.',
          actionLabel: 'Thử lại',
          onAction: state.refresh,
        ),
      );
    }
    if (!state.viewingToday) return _otherDay(state);
    final next = state.nextUp;
    final overdue = state.overdue;
    final today = state.today.where((t) => t.id != next?.id).toList();
    final progress = state.todayProgress;
    final pinned = state.showPinnedOnToday ? state.pinnedNotes.take(3).toList() : const <Note>[];
    if (!state.onboarded) return const Onboarding();
    final habits = state.showHabits ? state.habitsToday : const [];

    final topToday = state.topTasksOn(state.now);
    final narrow = MediaQuery.sizeOf(context).width < 360 || MediaQuery.textScalerOf(context).scale(1) > 1.5;

    // 5.1 (phương án A · Bento mềm): đầu trang có nền lá tre, các ô bento,
    // rồi các nhóm việc có tiêu đề dính khi cuộn.
    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: _BentoHeader(progress: progress, overdue: overdue.length, now: state.now, banners: [
          if (state.loadError != null)
            InfoBanner(
              tone: Tone.error,
              text: 'Không tải lại được dữ liệu mới nhất. Đang hiện dữ liệu đã tải trước đó.',
              action: TextButton(onPressed: state.refresh, child: const Text('Thử lại')),
            ),
          if (state.permission.notifications == false && state.open.any((t) => t.dueAt != null))
            InfoBanner(
              tone: Tone.warning,
              icon: Icons.notifications_off_rounded,
              title: 'Thông báo đang tắt',
              text: 'App sẽ không nhắc được. Bấm "Sửa ngay" để xem cần bật gì, có nút mở thẳng cài đặt.',
              action: TextButton(onPressed: () => openReminderCheck(context), child: const Text('Sửa ngay')),
            ),
          if (state.weekStoryDue && state.tasks.any((t) => t.done))
            InfoBanner(
              tone: Tone.info,
              icon: Icons.auto_stories_rounded,
              text: 'Tổng kết tuần trước đã sẵn sàng: vài con số nhẹ nhàng, không chấm điểm.',
              action: Wrap(children: [
                TextButton(onPressed: state.markStorySeen, child: const Text('Để sau')),
                TextButton(
                  onPressed: () {
                    state.markStorySeen();
                    openWeekStory(context, offset: -1);
                  },
                  child: const Text('Xem'),
                ),
              ]),
            ),
          if (!state.sampleIds.isEmpty)
            InfoBanner(
              tone: Tone.info,
              icon: Icons.science_outlined,
              text: 'Đang có dữ liệu mẫu để bạn xem thử. Xoá khi đã quen app, dữ liệu của bạn giữ nguyên.',
              action: TextButton(onPressed: () => removeSampleDataWithMessage(context), child: const Text('Xoá dữ liệu mẫu')),
            ),
        ]),
      ),
    ];
    void box(Widget w, {double top = Gap.md}) => slivers.add(SliverPadding(
          padding: EdgeInsets.fromLTRB(Gap.page, top, Gap.page, 0),
          sliver: SliverToBoxAdapter(child: w),
        ));

    if (state.nextOnly) {
      final focusTask = next ?? (overdue.isNotEmpty ? overdue.first : (today.isNotEmpty ? today.first : null));
      box(focusTask == null
          ? _emptyState(state, progress)
          : _NextCard(task: focusTask, now: state.now, large: true));
      box(
        Center(
          child: TextButton.icon(
            onPressed: () => state.setNextOnly(false),
            icon: const Icon(Icons.view_agenda_rounded),
            label: Text('Xem cả ngày (${overdue.length + today.length + (next == null ? 0 : 1)} việc)'),
          ),
        ),
        top: Gap.sm,
      );
    } else {
      final rendered = <String>{};
      for (final key in state.todaySections) {
        if (rendered.contains(key) || !state.todayShows(key)) continue;
        switch (key) {
          case 'next':
            if (next != null && !state.gentleToday) box(_NextCard(task: next, now: state.now));
          case 'progress' || 'countdown':
            rendered.addAll(['progress', 'countdown']);
            final showP = state.todayShows('progress') && progress.total > 0;
            final canGentle = !state.gentleToday && overdue.length + today.length >= 4;
            final cds = state.todayShows('countdown') ? state.todayCountdowns : const [];
            final tiles = [
              if (showP)
                _ProgressTile(
                  progress: progress,
                  onGentle: canGentle ? () => state.setGentleToday(true) : null,
                ),
              if (cds.isNotEmpty) _CountdownTile(c: cds.first, more: cds.length - 1),
            ];
            if (tiles.isEmpty) break;
            box(tiles.length == 1 || narrow
                ? Column(children: [
                    for (final (i, t) in tiles.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : Gap.sm), child: t),
                  ])
                : IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: tiles[0]),
                      const SizedBox(width: Gap.sm),
                      Expanded(child: tiles[1]),
                    ]),
                  ),
                top: Gap.sm);
          case 'habits':
            if (state.showHabits) box(_HabitsTile(habits: [...habits]), top: Gap.sm);
          case 'top':
            if (topToday.isNotEmpty && !state.gentleToday) {
              box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SectionHeader('Ba việc quan trọng', count: topToday.length, icon: Icons.star_rounded),
                for (final t in topToday) TaskTile(task: t, showDate: false),
              ]), top: Gap.xs);
            }
          case 'tasks':
            if (state.gentleToday) {
              box(_gentle(state, overdue.length + today.length + (next == null ? 0 : 1)), top: 0);
              break;
            }
            // Nếu thẻ Tiến độ đã ẩn thì vẫn giữ nút bật Ngày nhẹ nhàng độc lập.
            if (overdue.length + today.length >= 4 && !(state.todayShows('progress') && progress.total > 0)) {
              box(
                Align(
                  alignment: Alignment.centerLeft,
                  // 5.3: nút xuống dòng được khi chữ to (chip cũ bị cắt chữ).
                  child: TextButton.icon(
                    icon: const Icon(Icons.spa_outlined, size: 18),
                    label: const Text('Hôm nay mệt? Bật Ngày nhẹ nhàng'),
                    style: TextButton.styleFrom(
                      backgroundColor: context.colors.secondaryContainer.withValues(alpha: .6),
                      foregroundColor: context.colors.onSecondaryContainer,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md)),
                    ),
                    onPressed: () => state.setGentleToday(true),
                  ),
                ),
                top: Gap.sm,
              );
            }
            if (overdue.isNotEmpty) {
              slivers.add(_group(
                SectionHeader(
                  'Quá hạn',
                  count: overdue.length,
                  color: context.colors.error,
                  icon: Icons.error_outline_rounded,
                  collapsed: !_overdueOpen,
                  onToggle: () => setState(() => _overdueOpen = !_overdueOpen),
                  trailing: PopupMenuButton<String>(
                    tooltip: 'Xử lý tất cả việc quá hạn',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (v) => v == 'postpone' ? _postponeAll(overdue) : _completeAll(overdue),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'postpone', child: Text('Dời hết ${overdue.length} việc…')),
                      PopupMenuItem(value: 'done', child: Text('Đánh dấu xong cả ${overdue.length} việc')),
                    ],
                  ),
                ),
                _overdueOpen ? overdue : const [],
              ));
            }
            if (today.isNotEmpty) {
              slivers.add(_group(
                SectionHeader(next == null ? 'Hôm nay' : 'Còn lại hôm nay', count: today.length, icon: Icons.today_rounded),
                today,
                showDate: false,
              ));
            }
            if (next == null && overdue.isEmpty && today.isEmpty) box(_emptyState(state, progress), top: 0);
            if (!narrow) box(_DailyMoodBar(remaining: progress.left), top: Gap.sm);
            final done = state.doneToday;
            if (done.isNotEmpty) {
              slivers.add(_group(
                SectionHeader(
                  'Đã xong',
                  count: done.length,
                  color: context.status.done,
                  icon: Icons.task_alt_rounded,
                  collapsed: !state.doneGroupOpen,
                  onToggle: () => state.setDoneGroupOpen(!state.doneGroupOpen),
                ),
                state.doneGroupOpen ? done : const [],
              ));
            }
          case 'companion':
            if (state.cornerVisible) {
              box(CompanionPreview(
                onHide: () => state.setTodaySections(state.todaySections, {...state.hiddenTodaySections, 'companion'}),
              ));
            }
          case 'notes':
            if (pinned.isNotEmpty) {
              box(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const SectionHeader('Ghi chú đã ghim', icon: Icons.push_pin_rounded),
                for (final n in pinned) _PinnedNote(note: n),
              ]), top: 0);
            }
        }
      }
      box(_Overview(state: state), top: 0);
    }
    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: Gap.fabClearance)));

    final list = PandaRefresh(
      onRefresh: state.refresh,
      child: CustomScrollView(slivers: slivers),
    );
    // 5.4: ảnh nền chỉ cho màn Hôm nay.
    if (state.bgImage != null && !state.bgAll) {
      return Stack(children: [const Positioned.fill(child: AppBackground()), list]);
    }
    return list;
  }

  /// Một nhóm việc: tiêu đề dính ở đầu màn khi cuộn qua nhóm, có số đếm.
  Widget _group(Widget header, List<Task> tasks, {bool showDate = true}) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.page),
        sliver: SliverMainAxisGroup(slivers: [
          PinnedHeaderSliver(
            child: ColoredBox(
              color: context.colors.surface.withValues(alpha: context.read<AppState>().bgImage == null ? 1 : .88),
              child: header,
            ),
          ),
          SliverList.builder(
            itemCount: tasks.length,
            itemBuilder: (_, i) => TaskTile(key: ValueKey('today-${tasks[i].id}'), task: tasks[i], showDate: showDate),
          ),
        ]),
      );

  bool _gentleShowAll = false;

  /// Ngày nhẹ nhàng: tối đa 3 việc, ẩn việc không gấp (vẫn nhắc như cũ).
  Widget _gentle(AppState state, int total) {
    final picks = state.gentleTasks;
    final hidden = (total - picks.length).clamp(0, 999);
    final pet = state.housePet;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: Gap.md),
      Container(
        padding: const EdgeInsets.all(Gap.md),
        decoration: BoxDecoration(color: context.colors.secondaryContainer, borderRadius: BorderRadius.circular(Radii.lg)),
        child: Row(children: [
          if (pet != null)
            ExcludeSemantics(child: CatView(pet: pet, size: 56, animate: false, mood: CatMood.sleep)),
          if (pet != null) const SizedBox(width: Gap.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ngày nhẹ nhàng', style: context.text.titleMedium),
              Text('Hôm nay mình đi chậm thôi. Chỉ cần ${picks.isEmpty ? 'nghỉ ngơi' : '${picks.length} việc dưới đây'} là đủ. Lời nhắc đã đặt vẫn giữ nguyên.',
                  style: context.text.bodySmall),
            ]),
          ),
          TextButton(onPressed: () => state.setGentleToday(false), child: const Text('Tắt')),
        ]),
      ),
      if (picks.isNotEmpty) SectionHeader('Việc cho hôm nay', count: picks.length, icon: Icons.spa_rounded),
      for (final t in picks) TaskTile(task: t, showDate: false),
      if (hidden > 0)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _gentleShowAll = !_gentleShowAll),
            icon: Icon(_gentleShowAll ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            label: Text(_gentleShowAll ? 'Ẩn bớt' : 'Đã ẩn $hidden việc không gấp · Xem'),
          ),
        ),
      if (_gentleShowAll)
        for (final t in [...state.overdue, ...state.today].where((t) => !picks.any((p) => p.id == t.id)))
          Opacity(opacity: .7, child: TaskTile(task: t)),
    ]);
  }

  Widget _emptyState(AppState state, ({int done, int total, int left}) p) {
    if (state.tasks.isEmpty) {
      return StateView(
        kind: StateKind.empty,
        icon: Icons.add_task_rounded,
        title: 'Chưa có việc nào',
        message: 'Ghi nhanh việc cần nhớ, ReminderT sẽ nhắc bạn đúng lúc — kể cả khi không có mạng.',
        actionLabel: 'Thêm việc đầu tiên',
        onAction: () => showQuickAdd(context),
      );
    }
    final upcoming = state.upcoming.length;
    if (p.total > 0 && p.left == 0) {
      return StateView(
        kind: StateKind.success,
        title: 'Đã xong hết việc hôm nay',
        message: companionOn(context)
            ? '${MamSays.allDone(p.done)}${upcoming == 0 ? '' : ' Còn $upcoming việc sắp tới trong tab Việc.'}'
            : (upcoming == 0 ? 'Không còn việc nào sắp tới.' : 'Còn $upcoming việc sắp tới trong tab Việc.'),
        actionLabel: 'Tổng kết ngày',
        onAction: () => openDayReview(context),
      );
    }
    return StateView(
      kind: StateKind.empty,
      icon: Icons.wb_sunny_rounded,
      title: 'Hôm nay chưa có việc nào có hạn',
      message: upcoming == 0 ? null : 'Còn $upcoming việc sắp tới trong tab Việc.',
      actionLabel: 'Thêm việc cho hôm nay',
      onAction: () => showQuickAdd(context),
    );
  }

  /// Xem một ngày khác trên dải tuần.
  Widget _otherDay(AppState state) {
    final day = state.selectedDay;
    final items = state.tasksOn(day);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.fabClearance),
      children: [
        Row(children: [
          Expanded(
            child: Text(formatLongDate(day), style: context.text.titleMedium),
          ),
          TextButton.icon(
            onPressed: () => state.selectDay(state.now),
            icon: const Icon(Icons.today_rounded),
            label: const Text('Về hôm nay'),
          ),
        ]),
        const WeekStrip(),
        if (items.isEmpty)
          StateView(
            kind: StateKind.empty,
            icon: Icons.event_available_rounded,
            title: 'Ngày này chưa có việc',
            actionLabel: 'Thêm việc cho ngày này',
            onAction: () => showQuickAdd(context, day: day),
          )
        else ...[
          SectionHeader('Việc trong ngày', count: items.length, icon: Icons.event_note_rounded),
          for (final t in items) TaskTile(task: t, showDate: false),
        ],
      ],
    );
  }

  Future<void> _completeAll(List<Task> overdue) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Đánh dấu xong ${overdue.length} việc?'),
        content: const Text('Việc lặp sẽ chuyển sang lần kế tiếp.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xong hết')),
        ],
      ),
    );
    if (ok != true) return;
    final r = await state.completeMany(overdue.map((t) => t.id!));
    final parts = ['Đã xong ${r.changed} việc.'];
    if (r.failed > 0) parts.add('${r.failed} việc không lưu được.');
    if (r.reminderFailed > 0) parts.add('${r.reminderFailed} lần lặp kế tiếp chưa đặt được lời nhắc.');
    showMessage(messenger, parts.join(' '), error: r.failed + r.reminderFailed > 0);
  }

  Future<void> _postponeAll(List<Task> overdue) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final due = await showPostponeSheet(context, title: 'Dời ${overdue.length} việc quá hạn sang');
    if (due == null) return;
    final r = await state.postponeMany(overdue.map((t) => t.id!), due);
    final parts = ['Đã dời ${r.changed} việc sang ${formatDue(due).toLowerCase()}.'];
    if (r.failed > 0) parts.add('${r.failed} việc không dời được.');
    if (r.reminderFailed > 0) parts.add('${r.reminderFailed} việc chưa đặt được lời nhắc.');
    showMessage(messenger, parts.join(' '), error: r.failed + r.reminderFailed > 0);
  }
}

/// Đầu trang Hôm nay (phương án A · Bento mềm): nền lá tre nhạt, lời chào theo
/// giờ, ngày dương + âm, một dòng tóm tắt, nhân vật nhỏ và dải tuần.
class _BentoHeader extends StatelessWidget {
  const _BentoHeader({required this.progress, required this.overdue, required this.now, this.banners = const []});
  final ({int done, int total, int left}) progress;
  final int overdue;
  final DateTime now;
  final List<Widget> banners;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final state = context.watch<AppState>();
    final summary = p.total == 0
        ? 'Hôm nay chưa có việc có hạn'
        : (p.left == 0 ? 'Đã xong tất cả ${p.total} việc' : 'Còn ${p.left} việc cần làm');
    final mood = p.total > 0 && p.left == 0
        ? Mood.cheer
        : (now.hour >= 22 || now.hour < 5 ? Mood.sleepy : (p.total == 0 ? Mood.wave : Mood.happy));
    final lunar = solarToLunar(now);
    final bigText = MediaQuery.textScalerOf(context).scale(1) >= 1.6;
    final bg = context.select<AppState, (bool, bool)>((s) => (s.bgImage != null, s.bgAll));
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 420) return;
        if (state.haptics) HapticFeedback.selectionClick();
        final cur = state.selectedDay;
        state.selectDay(DateTime(cur.year, cur.month, cur.day + (v < 0 ? 1 : -1)));
      },
      child: Stack(children: [
        // 5.4: có ảnh nền thì ảnh thay cho nền lá tre (ảnh cho mọi màn đã nằm dưới cùng).
        if (!bg.$1) Positioned.fill(child: LeafBackdrop(hour: now.hour)),
      Padding(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceContainerLowest.withValues(alpha: context.isDark ? .45 : .72),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: context.colors.outlineVariant.withValues(alpha: .45)),
                  ),
                  child: Text(
                    '${formatLongDate(now)} · ${lunar.day}/${lunar.month} âm',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelMedium?.copyWith(color: context.status.subtle, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Chỉ việc tiếp theo',
              icon: const Icon(Icons.center_focus_strong_rounded),
              onPressed: () => state.setNextOnly(true),
            ),
            IconButton(
              tooltip: 'Tuỳ chỉnh màn Hôm nay',
              icon: const Icon(Icons.tune_rounded),
              onPressed: () => editTodaySections(context),
            ),
          ]),
          Semantics(
            container: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Chữ rất lớn: bỏ lời chào để việc tiếp theo hiện ngay trên màn đầu.
                  if (!bigText) ...[
                    Semantics(
                      header: true,
                      child: Text(greeting(now), style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(
                    overdue > 0 && p.left > 0 ? '$summary · $overdue quá hạn' : summary,
                    style: context.text.bodyLarge?.copyWith(color: context.status.subtle),
                  ),
                  if (companionOn(context) && state.charOnToday && !bigText)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(cheerLine(p, overdue, now, state.petIsMain ? state.pet?.name : null),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodySmall?.copyWith(color: context.colors.primary)),
                    ),
                ]),
              ),
              if (!bigText) _HeaderCharacter(mood: mood),
            ]),
          ),
          const SizedBox(height: Gap.sm),
          const WeekStrip(),
          for (final b in banners) Padding(padding: const EdgeInsets.only(top: Gap.md), child: b),
        ]),
      ),
    ]),
    );
  }
}

/// Thanh check-in năng lượng nhẹ nhàng đầu ngày (1 chạm, không chấm điểm).
class _DailyMoodBar extends StatelessWidget {
  const _DailyMoodBar({required this.remaining});
  final int remaining;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final mood = state.todayMood;
    final colors = context.colors;
    final dark = context.isDark;
    final petName = state.petIsMain ? (state.pet?.name ?? 'Tròn') : 'Nhắc nhẹ';

    if (mood != null) {
      final (icon, tint, msg) = switch (mood) {
        'high' => (Icons.wb_sunny_rounded, const Color(0xFFF5A623), '$petName: Năng lượng tràn đầy! Làm gọn việc quan trọng nhất nhé.'),
        'tired' => (Icons.cloud_rounded, colors.tertiary, '$petName: Hôm nay hơi mệt, cứ làm thật chậm từng việc nhỏ thôi.'),
        _ => (Icons.eco_rounded, context.brand.mint, '$petName: Nhịp ổn định rồi, mình đi cùng bạn hôm nay nhé!'),
      };
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLowest.withValues(alpha: dark ? .52 : .80),
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: tint.withValues(alpha: .32)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: tint),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                msg,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(color: colors.onSurface),
              ),
            ),
            if (mood == 'tired' && !state.gentleToday && remaining >= 2) ...[
              const SizedBox(width: Gap.xs),
              TextButton(
                onPressed: () => state.setGentleToday(true),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Nhẹ nhàng'),
              ),
            ],
            IconButton(
              tooltip: 'Đổi trạng thái hôm nay',
              icon: Icon(Icons.close_rounded, size: 18, color: context.status.subtle),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: EdgeInsets.zero,
              onPressed: () => state.setTodayMood(null),
            ),
          ],
        ),
      );
    }

    Widget pill(String id, IconData icon, String label, Color accent) => InkWell(
          onTap: () {
            if (state.haptics) HapticFeedback.selectionClick();
            state.setTodayMood(id);
          },
          borderRadius: BorderRadius.circular(99),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: dark ? .16 : .11),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: accent.withValues(alpha: .28)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 15, color: accent),
                  const SizedBox(width: 4),
                  Text(label, style: context.text.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest.withValues(alpha: dark ? .46 : .76),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: dark ? .40 : .50)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Gap.xs,
        runSpacing: Gap.xs,
        children: [
          Text('Hôm nay bạn thấy thế nào?', style: context.text.labelMedium?.copyWith(color: context.status.subtle)),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              pill('high', Icons.wb_sunny_rounded, 'Tràn đầy', const Color(0xFFF5A623)),
              pill('normal', Icons.eco_rounded, 'Ổn áp', context.brand.mint),
              pill('tired', Icons.cloud_rounded, 'Hơi mệt', colors.tertiary),
            ],
          ),
        ],
      ),
    );
  }
}

/// Thẻ "Tiếp theo" lớn: màu chủ đạo, giờ dạng chip, ba nút trong tầm ngón cái.
class _NextCard extends StatelessWidget {
  const _NextCard({required this.task, required this.now, this.large = false});
  final Task task;
  final DateTime now;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bg = colors.primary;
    final fg = colors.onPrimary;
    final start = task.startAt;
    final due = task.dueAt;
    final inProgress = start != null && !start.isAfter(now);
    final at = start != null && !inProgress ? start : due;
    final mins = at?.difference(now).inMinutes;
    final String left;
    if (inProgress) {
      left = 'Đang diễn ra, kết thúc ${formatTime(due!)}';
    } else if (mins == null) {
      left = '';
    } else if (mins < 0) {
      left = 'Quá hạn ${formatDue(due, now: now).toLowerCase()}';
    } else if (mins < 24 * 60) {
      // "Còn 30 phút" dễ hiểu nhầm là thời gian còn lại của khung giờ; nói rõ.
      final span = mins < 60 ? '${mins < 1 ? 1 : mins} phút' : '${mins ~/ 60} giờ ${mins % 60 == 0 ? '' : '${mins % 60} phút'}'.trim();
      left = start != null ? 'Bắt đầu sau $span' : 'Còn $span đến hạn';
    } else {
      left = formatDue(at, now: now);
    }
    final timeChip = at == null ? null : (start != null ? '${formatTime(start)}–${formatTime(due!)}' : formatTime(due!));
    final showFocus = context.select<AppState, bool>((s) => s.showFocus);
    final actions = TaskActions(context);
    final busy = context.select<AppState, bool>((s) => s.isBusy(task.id));
    final btnStyle = FilledButton.styleFrom(backgroundColor: fg, foregroundColor: bg, minimumSize: const Size(0, 48));
    final oneRow = MediaQuery.textScalerOf(context).scale(1) <= 1.15;
    final ghost = OutlinedButton.styleFrom(
      foregroundColor: fg,
      backgroundColor: fg.withValues(alpha: .10),
      side: BorderSide(color: fg.withValues(alpha: .35)),
      minimumSize: const Size(0, 48),
    );
    final bgEnd = Color.lerp(bg, context.isDark ? colors.primaryContainer : Color.lerp(bg, context.brand.accent, .35)!, .28)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.lg),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [bg, bgEnd]),
        border: Border.all(color: Colors.white.withValues(alpha: context.isDark ? .14 : .22)),
        boxShadow: softShadow(context),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.lg),
        clipBehavior: Clip.antiAlias,
        elevation: 0,
        child: InkWell(
          onTap: () => openTaskEditor(context, task),
          child: Stack(
            children: [
              Positioned(
                right: -28,
                top: -28,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [fg.withValues(alpha: .16), fg.withValues(alpha: 0)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, large ? Gap.lg : Gap.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: Gap.sm, runSpacing: Gap.xs, children: [
                Semantics(
                  header: true,
                  child: Text('TIẾP THEO',
                      style: context.text.labelMedium?.copyWith(color: fg.withValues(alpha: .85), letterSpacing: 1.2, fontWeight: FontWeight.w700)),
                ),
                if (timeChip != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: fg.withValues(alpha: .18), borderRadius: BorderRadius.circular(99)),
                    child: Text(timeChip, style: context.text.labelLarge?.copyWith(color: fg, fontWeight: FontWeight.w700)),
                  ),
              ]),
              SizedBox(height: large ? Gap.md : Gap.sm),
              Text(task.title,
                  maxLines: large ? 4 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: (large ? context.text.headlineSmall : context.text.titleLarge)
                      ?.copyWith(color: fg, fontWeight: FontWeight.w800)),
              if (left.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(left, style: context.text.bodyMedium?.copyWith(color: fg.withValues(alpha: .9))),
              ],
              SizedBox(height: large ? Gap.lg : Gap.md),
              // 5.1: ba nút trên một hàng khi đủ chỗ (không rơi "Tập trung" xuống
              // dòng riêng); chữ lớn / màn hẹp thì xuống dòng như cũ.
              LayoutBuilder(builder: (context, box) {
                final buttons = [
                  FilledButton.icon(
                    style: oneRow ? btnStyle.merge(_tight) : btnStyle,
                    onPressed: busy ? null : () => actions.complete(task),
                    icon: const Icon(Icons.check_rounded),
                    label: const _Fit('Xong'),
                  ),
                  OutlinedButton.icon(
                    style: oneRow ? ghost.merge(_tightOutline) : ghost,
                    onPressed: busy ? null : () => actions.postpone(task),
                    icon: const Icon(Icons.schedule_send_rounded),
                    label: const _Fit('Hoãn'),
                  ),
                  if (showFocus)
                    OutlinedButton.icon(
                      style: oneRow ? ghost.merge(_tightOutline) : ghost,
                      onPressed: busy ? null : () => openFocus(context, taskId: task.id),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const _Fit('Tập trung'),
                    ),
                ];
                if (oneRow && box.maxWidth >= 280) {
                  return Row(children: [
                    for (final (i, b) in buttons.indexed) ...[
                      if (i > 0) const SizedBox(width: Gap.sm),
                      Expanded(flex: i == 2 ? 4 : 3, child: b),
                    ],
                  ]);
                }
                return Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: buttons);
              }),
            ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ô bento: nền bo tròn lớn, viền mảnh sắc nét, chạm được.
class _Tile extends StatelessWidget {
  const _Tile({required this.color, required this.child, this.onTap, this.label});
  final Color color;
  final Widget child;
  final VoidCallback? onTap;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Semantics(
      button: onTap != null,
      label: label,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: context.colors.outlineVariant.withValues(alpha: dark ? .45 : .5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(Gap.md), child: child),
        ),
      ),
    );
  }
}

/// Ô tiến độ: vòng tròn xong/tổng kèm lối tắt Ngày nhẹ nhàng gọn trong 1 thẻ.
class _ProgressTile extends StatelessWidget {
  const _ProgressTile({required this.progress, this.onGentle});
  final ({int done, int total, int left}) progress;
  final VoidCallback? onGentle;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    final b = context.brand;
    // 5.3: chữ to thì vòng tròn to theo và số % tự co cho vừa trong vòng.
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final ring = 52 * scale.clamp(1.0, 1.45);
    final bigText = scale >= 1.3 || MediaQuery.sizeOf(context).width < 360;
    return _Tile(
      color: context.colors.surfaceContainerLow,
      label: 'Tiến độ hôm nay: xong ${p.done} trên ${p.total} việc. Chạm để xem cách tính.',
      onTap: () => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cách tính tiến độ'),
          content: const Text(progressExplanation),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu'))],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            ExcludeSemantics(
              child: SizedBox(
                width: ring,
                height: ring,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: p.total == 0 ? 0 : p.done / p.total),
                  duration: context.motion(const Duration(milliseconds: 500)),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => Stack(alignment: Alignment.center, children: [
                    Positioned.fill(
                      child: CircularProgressIndicator(
                        value: v,
                        strokeWidth: 7,
                        strokeCap: StrokeCap.round,
                        color: b.mint,
                        backgroundColor: b.mintSoft,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.all(ring * .2),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('${(v * 100).round()}%', style: context.text.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: ExcludeSemantics(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CountUp(p.done, format: (v) => '$v/${p.total}', style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  Text(
                    p.left == 0 ? 'xong hết rồi' : 'việc đã xong · còn ${p.left}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall?.copyWith(color: context.status.subtle),
                  ),
                ]),
              ),
            ),
            if (!bigText && onGentle != null)
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: const Size(48, 40),
                  tapTargetSize: MaterialTapTargetSize.padded,
                ),
                onPressed: onGentle,
                icon: const Icon(Icons.spa_outlined, size: 16),
                label: const Text('Nhẹ nhàng'),
              )
            else if (!bigText)
              ExcludeSemantics(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: p.left == 0 ? b.mintSoft : context.colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    p.left == 0 ? 'Hoàn thành' : 'Còn ${p.left}',
                    style: context.text.labelMedium?.copyWith(
                      color: p.left == 0 ? b.mint : context.status.subtle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ]),
          if (bigText && onGentle != null) ...[
            const SizedBox(height: Gap.xs),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: onGentle,
                icon: const Icon(Icons.spa_outlined, size: 16),
                label: const Text('Ngày nhẹ nhàng'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Ô đếm ngược gần nhất.
class _CountdownTile extends StatelessWidget {
  const _CountdownTile({required this.c, this.more = 0});
  final Countdown c;
  final int more;

  @override
  Widget build(BuildContext context) {
    final now = context.select<AppState, DateTime>((s) => s.now);
    final n = c.daysLeft(now);
    final b = context.brand;
    final big = n == 0 ? 'Hôm nay' : (n == 1 ? 'Ngày mai' : '$n ngày');
    return _Tile(
      color: b.accentSoft,
      label: '${daysLeftLabel(n)} đến ${c.name}${more > 0 ? '. Còn $more sự kiện khác' : ''}. Chạm để xem đếm ngược.',
      onTap: () => openCountdowns(context),
      child: ExcludeSemantics(
        child: Row(children: [
          Icon(namedIcons[c.icon] ?? Icons.event_rounded, color: b.accent, size: 32),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(big, style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text(
                'đến ${c.name}${more > 0 ? ' · +$more' : ''}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodySmall?.copyWith(color: context.status.subtle),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Ô thói quen hôm nay: một bề mặt thống nhất, không lồng thẻ con.
class _HabitsTile extends StatelessWidget {
  const _HabitsTile({required this.habits});
  final List<Habit> habits;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final dark = context.isDark;
    final b = context.brand;
    return Material(
      color: context.colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
        side: BorderSide(color: b.mint.withValues(alpha: dark ? .28 : .24)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: b.mintSoft.withValues(alpha: dark ? .55 : .7),
          padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xs, Gap.xs, Gap.xs),
          child: Row(children: [
            Icon(Icons.spa_rounded, size: 20, color: b.mint),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(habits.isEmpty ? 'Thói quen hôm nay' : 'Thói quen hôm nay · ${habits.length}',
                    style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ),
            TextButton(onPressed: () => openHabits(context), child: Text(state.habits.isEmpty ? 'Tạo' : 'Tất cả')),
          ]),
        ),
        if (habits.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.md),
            child: Text(
              state.habits.isEmpty ? 'Xây một thói quen nhỏ mỗi ngày: chạm "Tạo".' : 'Hôm nay là ngày nghỉ của mọi thói quen.',
              style: context.text.bodyMedium?.copyWith(color: context.status.subtle),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.xs, vertical: Gap.xs),
            child: Column(children: [
              for (final (i, h) in habits.indexed) ...[
                if (i > 0) Divider(indent: Gap.md, endIndent: Gap.md, color: context.colors.outlineVariant.withValues(alpha: .45)),
                HabitCard(habit: h, dense: true, flat: true),
              ],
            ]),
          ),
      ]),
    );
  }
}

class _PinnedNote extends StatelessWidget {
  const _PinnedNote({required this.note});
  final Note note;

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Gap.xs),
      child: Material(
        color: context.colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: context.colors.outlineVariant.withValues(alpha: dark ? .45 : .5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(Icons.push_pin_rounded, color: context.colors.primary, semanticLabel: 'Đã ghim'),
          title: Text(note.secret ? 'Ghi chú bí mật' : note.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          subtitle: note.content.isEmpty || note.secret
              ? null
              : Text(note.content, maxLines: 2, overflow: TextOverflow.ellipsis),
          onTap: () => openNoteEditor(context, note),
        ),
      ),
    );
  }
}

/// Tổng quan gọn: tuần này đã xong bao nhiêu việc, tập trung bao lâu.
class _Overview extends StatelessWidget {
  const _Overview({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final st = state.stats;
    final now = state.now;
    var focus = 0;
    for (var i = 0; i < now.weekday; i++) {
      focus += state.focusMinutesOn(DateTime(now.year, now.month, now.day - i));
    }
    final items = [
      (Icons.task_alt_rounded, '${st.doneThisWeek} việc xong tuần này'),
      if (state.showFocus && focus > 0) (Icons.timer_rounded, '${formatDuration(focus)} tập trung'),
      if (st.streak > 1) (Icons.local_fire_department_rounded, 'Chuỗi ${st.streak} ngày'),
    ];
    final reviewed = state.reviewOf(now) != null;
    return Padding(
      padding: const EdgeInsets.only(top: Gap.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!(st.doneThisWeek == 0 && items.length == 1))
          Wrap(spacing: Gap.md, runSpacing: Gap.xs, children: [
            for (final (icon, text) in items) MetaItem(icon: icon, text: text),
          ]),
        const SizedBox(height: Gap.sm),
        OutlinedButton.icon(
          onPressed: () => openDayReview(context),
          icon: Icon(reviewed ? Icons.check_circle_rounded : Icons.nightlight_round),
          label: Text(reviewed ? 'Đã tổng kết hôm nay · Xem lại' : 'Tổng kết ngày & chuẩn bị ngày mai'),
        ),
      ]),
    );
  }
}

/// Nhân vật nhỏ cạnh lời chào: thú cưng chính (mèo / gấu trúc) hoặc Bạn Mầm.
/// Ẩn được trong Cài đặt; chạm để mở Góc đồng hành.
///
/// 5.1: vẫy chào một lần vào buổi sáng đầu tiên mở app trong ngày; vừa xong
/// việc thì vui lên khoảng 2,5 giây (nảy nhẹ), xong hết thì mừng rỡ.
class _HeaderCharacter extends StatefulWidget {
  const _HeaderCharacter({required this.mood});
  final Mood mood;

  @override
  State<_HeaderCharacter> createState() => _HeaderCharacterState();
}

class _HeaderCharacterState extends State<_HeaderCharacter> {
  Timer? _timer;
  bool _waving = false;
  DateTime? _shownReaction;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    final now = state.now;
    final key = dayKey(now);
    if (now.hour >= 5 && now.hour < 11 && state.wavedDay != key) {
      state.wavedDay = key;
      _waving = true;
      _timer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() => _waving = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!companionOn(context) || !state.charOnToday) return const SizedBox.shrink();
    // Phản ứng sau khi xong việc: giữ trong 2,5 giây rồi trở lại bình thường.
    final r = state.reactedAt;
    final reacting = r != null && state.now.difference(r).inMilliseconds.abs() < 2500;
    if (reacting && _shownReaction != r) {
      _shownReaction = r;
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 2500), () {
        if (mounted) setState(() {});
      });
    }
    final mood = reacting ? Mood.cheer : (_waving ? Mood.wave : widget.mood);
    final pet = state.petIsMain ? state.pet : null;
    final Widget rawArt = pet != null
        ? CatView(
            pet: pet,
            size: 60,
            animate: false,
            mood: switch (mood) {
              Mood.cheer => CatMood.happy,
              Mood.sleepy => CatMood.sleep,
              Mood.wave => CatMood.happy,
              _ => CatMood.idle,
            },
          )
        : Mam(mood: mood, size: 56);
    final Widget art = pet?.id != null ? Hero(tag: 'pet-hero-${pet!.id}', child: rawArt) : rawArt;
    // Hào quang tròn mềm đổi sắc theo tâm trạng (ăn mừng / buồn ngủ / thường).
    final isCheer = mood == Mood.cheer;
    final isSleep = mood == Mood.sleepy;
    final ringColor = isCheer
        ? context.brand.mint.withValues(alpha: context.isDark ? .55 : .75)
        : isSleep
            ? context.colors.primary.withValues(alpha: .35)
            : Colors.white.withValues(alpha: context.isDark ? .12 : .85);
    final framed = Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: context.colors.surfaceContainerLowest.withValues(alpha: context.isDark ? .38 : .82),
            border: Border.all(color: ringColor, width: isCheer ? 2.0 : 1.5),
            boxShadow: context.isDark
                ? null
                : [
                    BoxShadow(
                      color: (isCheer ? context.brand.mint : context.colors.primary).withValues(alpha: isCheer ? .22 : .10),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: art,
        ),
        if (isCheer)
          const Positioned(
            right: -2,
            top: -2,
            child: IgnorePointer(
              child: Icon(Icons.auto_awesome_rounded, size: 16, color: Color(0xFFFFB74D)),
            ),
          ),
      ],
    );
    // Nảy nhẹ khi phản ứng (tắt khi giảm chuyển động).
    final bouncy = TweenAnimationBuilder<double>(
      key: ValueKey(reacting ? r : (_waving ? 'wave' : 'idle')),
      tween: Tween(begin: reacting || _waving ? .8 : 1, end: 1),
      duration: context.motion(Motion.slow),
      curve: Motion.bounce,
      builder: (_, v, child) => Transform.scale(scale: v, child: child),
      child: framed,
    );
    if (!state.cornerVisible || !state.companionChosen || state.companionMode == 'later') return bouncy;
    return Semantics(
      button: true,
      label: pet != null ? 'Mở nhà của ${pet.name}' : 'Mở Góc đồng hành',
      excludeSemantics: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => openCompanionCorner(context, tab: pet != null ? CornerTab.pet : null),
        child: bouncy,
      ),
    );
  }
}

/// Một câu động viên ngắn theo tình huống và buổi; không trách móc, không thúc ép.
String cheerLine(({int done, int total, int left}) p, int overdue, DateTime now, String? petName) {
  final who = petName ?? 'Mầm';
  if (p.total > 0 && p.left == 0) return '$who: Xong hết rồi, nghỉ ngơi chút nhé!';
  if (overdue > 0) return '$who: Từng việc một thôi, không cần vội.';
  if (now.hour >= 22 || now.hour < 5) return '$who: Muộn rồi, mai mình làm tiếp nha.';
  if (p.done > 0) return '$who: Bạn đã xong ${p.done} việc. Giữ nhịp nhẹ nhàng nhé.';
  if (now.hour >= 5 && now.hour < 9) return '$who: Chào sáng sớm, bắt đầu thật êm nhé.';
  if (p.total == 0) return '$who: Hôm nay thong thả, thêm việc khi cần nhé.';
  return '$who: Bắt đầu từ việc nhỏ nhất nhé.';
}


/// 5.1: xoá dữ liệu mẫu bằng một chạm, báo rõ kết quả.
Future<void> removeSampleDataWithMessage(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final n = await context.read<AppState>().removeSampleData();
    showMessage(messenger, n == 0 ? 'Dữ liệu mẫu đã được xoá từ trước.' : 'Đã xoá $n mục mẫu. Dữ liệu bạn tự tạo vẫn còn nguyên.');
  } catch (e) {
    showMessage(messenger, friendlyError('xoá dữ liệu mẫu', e), error: true);
  }
}


final _tight = FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8));
final _tightOutline = OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8));

/// Nhãn nút co nhẹ thay vì bị cắt khi hàng hẹp.
class _Fit extends StatelessWidget {
  const _Fit(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, child: Text(text, maxLines: 1));
}
