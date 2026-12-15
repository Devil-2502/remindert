import 'dart:math' as math;
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/auto_schedule.dart';
import '../data/models.dart';
import '../data/planner_extra.dart';
import '../data/planner_models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'device_events.dart';
import 'format.dart';
import 'quick_add.dart';
import 'task_actions.dart';
import 'task_editor.dart';
import 'task_tile.dart';

enum CalView { day, week, month }

const _hourHeight = 60.0;
const _gutter = 52.0;

/// Tên việc bị trùng nếu thả ở chỗ đang trỏ (hiện ngay dưới khối đang kéo).
final _dragClash = ValueNotifier<String?>(null);

Widget _withClashHint(Widget feedback) => Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    feedback,
    ValueListenableBuilder<String?>(
      valueListenable: _dragClash,
      builder: (context, name, _) => name == null
          ? const SizedBox.shrink()
          : Material(
              color: context.status.high,
              borderRadius: BorderRadius.circular(99),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(
                  'Trùng giờ với "$name"',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelMedium?.copyWith(
                    color: ThemeData.estimateBrightnessForColor(context.status.high) == Brightness.dark ? Colors.white : Colors.black,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
    ),
  ],
);

/// Lịch: xem theo ngày (dòng thời gian, kéo thả để dời), tuần (danh sách
/// theo ngày) và tháng (lưới). Dùng chung dữ liệu với danh sách việc và
/// chung ngày đang chọn với dải tuần ở Hôm nay.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  CalView _view = CalView.day;

  void _shift(AppState state, int dir) {
    final d = state.selectedDay;
    state.selectDay(switch (_view) {
      CalView.day => DateTime(d.year, d.month, d.day + dir),
      CalView.week => DateTime(d.year, d.month, d.day + 7 * dir),
      CalView.month => DateTime(d.year, d.month + dir, math.min(d.day, 28)),
    });
  }

  String _title(DateTime d) {
    switch (_view) {
      case CalView.day:
        return formatLongDate(d);
      case CalView.week:
        final s = startOfWeek(d);
        final e = s.add(const Duration(days: 6));
        return s.month == e.month ? '${s.day}–${e.day} tháng ${e.month}' : '${s.day}/${s.month} – ${e.day}/${e.month}';
      case CalView.month:
        return 'Tháng ${d.month}, ${d.year}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.loading) return const Center(child: CircularProgressIndicator(semanticsLabel: 'Đang tải'));
    final day = state.selectedDay;
    final isToday = state.viewingToday;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<CalView>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: CalView.day,
                  label: FittedBox(child: Text('Ngày')),
                ),
                ButtonSegment(
                  value: CalView.week,
                  label: FittedBox(child: Text('Tuần')),
                ),
                ButtonSegment(
                  value: CalView.month,
                  label: FittedBox(child: Text('Tháng')),
                ),
              ],
              selected: {_view},
              onSelectionChanged: (v) => setState(() => _view = v.first),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.xs),
          child: Row(
            children: [
              IconButton(tooltip: 'Trước', icon: const Icon(Icons.chevron_left_rounded), onPressed: () => _shift(state, -1)),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(_title(day), textAlign: TextAlign.center, style: context.text.titleMedium, maxLines: 2),
                ),
              ),
              IconButton(tooltip: 'Sau', icon: const Icon(Icons.chevron_right_rounded), onPressed: () => _shift(state, 1)),
            ],
          ),
        ),
        if (!isToday)
          TextButton.icon(
            onPressed: () => state.selectDay(state.now),
            icon: const Icon(Icons.today_rounded),
            label: const Text('Về hôm nay'),
          ),
        Expanded(
          child: switch (_view) {
            CalView.day => _DayView(key: ValueKey(dayKey(day)), day: day),
            CalView.week => _WeekView(
              day: day,
              onOpenDay: (d) {
                state.selectDay(d);
                setState(() => _view = CalView.day);
              },
            ),
            CalView.month => _MonthView(day: day),
          },
        ),
      ],
    );
  }
}

// ---------------- Ngày ----------------

class _DayView extends StatefulWidget {
  const _DayView({super.key, required this.day});
  final DateTime day;

  @override
  State<_DayView> createState() => _DayViewState();
}

class _DayViewState extends State<_DayView> {
  final _scroll = ScrollController();
  final _startKey = GlobalKey();
  int? _hoverSlot;
  String? _hoverClash; // Tên việc bị trùng nếu thả vào ô đang trỏ.
  final _timelineKey = GlobalKey();
  bool _scrolled = false;
  bool _showEarly = false;
  bool _deadlinesOpen = false;

  /// Giờ hiện ra đầu tiên: giờ hiện tại (hôm nay) hoặc 7 giờ sáng.
  int get _startHour {
    final now = context.read<AppState>().now;
    final base = isSameDay(now, widget.day) ? math.max(0, now.hour - 1) : 7;
    return _clashHour == null ? base : math.min(base, math.max(0, _clashHour! - 1));
  }

  int? _clashHour; // Có trùng giờ: cuộn tới cụm trùng đầu tiên để thấy ngay.

  /// Cuộn tới giờ bắt đầu, trừ khi đầu trang có cảnh báo trùng giờ hoặc hạn chót
  /// (để người dùng thấy chúng trước).
  void _autoScroll(bool keepTop) {
    if (_scrolled) return;
    _scrolled = true;
    if (keepTop) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _startKey.currentContext;
      if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, alignment: .05);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final day = widget.day;
    final all = state.tasksOn(day);
    final blocks = all.where((t) => t.isBlock && isSameDay(t.startAt!, day)).toList()..sort((a, b) => a.startAt!.compareTo(b.startAt!));
    final deadlines = all.where((t) => !blocks.contains(t)).toList();
    final clashes = _clashCount(blocks.where((t) => !t.done).toList());
    // 5.2: sự kiện trong lịch của máy (chỉ đọc).
    final events = state.eventsOn(day);
    final timedEvents = events.where((e) => e.timedOn(day)).toList();
    final dayEvents = events.where((e) => !e.timedOn(day)).toList();
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final hourH = _hourHeight * math.max(1, textScale * 0.8);
    // Mặc định bắt đầu từ 6 giờ (hoặc sớm hơn nếu có việc), đỡ phải cuộn qua đêm.
    final starts = [for (final b in blocks) b.startAt!.hour, for (final e in timedEvents) e.start.hour];
    final earliest = starts.isEmpty ? 24 : starts.reduce(math.min);
    final firstHour = _showEarly ? 0 : math.min(6, earliest);
    _clashHour = clashes > 0 ? _firstClash(blocks.where((t) => !t.done).toList())?.hour : null;
    _autoScroll(clashes > 0 && textScale > 1.3);

    final tray = state.unscheduled.where((t) => t.deletedAt == null).toList();
    final list = ListView(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, tray.isEmpty ? Gap.fabClearance : Gap.lg),
      children: [
        if (clashes > 0 && textScale > 1.3)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: InfoBanner(
              tone: Tone.warning,
              icon: Icons.layers_rounded,
              text: '$clashes khung giờ bị trùng trong ngày. Kéo khối sang giờ khác hoặc chạm vào khối để dời.',
            ),
          ),
        // 5.1: hạn chót thu gọn mặc định để dòng thời gian hiện ngay.
        if (deadlines.isNotEmpty) ...[
          SectionHeader(
            'Hạn chót trong ngày',
            count: deadlines.length,
            icon: Icons.flag_rounded,
            collapsed: !_deadlinesOpen,
            onToggle: () => setState(() => _deadlinesOpen = !_deadlinesOpen),
          ),
          if (_deadlinesOpen)
            for (final t in deadlines) TaskTile(task: t, showDate: false)
          else
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.xs,
              children: [
                for (final t in deadlines.where((t) => !t.done).take(4))
                  ActionChip(
                    avatar: Icon(
                      Icons.flag_rounded,
                      size: 16,
                      color: t.overdueAt(state.now) ? context.colors.error : context.colors.primary,
                    ),
                    label: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: Text('${formatTime(t.dueAt!)} · ${t.title}', maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                    onPressed: () => openTaskEditor(context, t),
                  ),
              ],
            ),
          const SizedBox(height: Gap.sm),
        ],
        if (dayEvents.isNotEmpty) ...[
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.xs,
            children: [for (final e in dayEvents) DeviceEventChip(event: e, day: day)],
          ),
          const SizedBox(height: Gap.sm),
        ],
        if (all.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Text(
              'Chưa có việc. Chạm vào một giờ để thêm; giữ và kéo khối để dời.',
              style: context.text.bodyMedium?.copyWith(color: context.status.subtle),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.xs),
          child: Wrap(
            spacing: Gap.md,
            runSpacing: 2,
            children: [
              const MetaItem(icon: Icons.view_agenda_rounded, text: 'Khối = việc chiếm khung giờ'),
              const MetaItem(icon: Icons.flag_rounded, text: 'Cờ = việc chỉ có hạn chót'),
              if (timedEvents.isNotEmpty)
                const MetaItem(icon: Icons.event_rounded, text: 'Làn phải = sự kiện lịch máy'),
            ],
          ),
        ),
        // Nút 1 chạm "Tròn xếp lịch" nổi bật khi còn việc chưa xếp vào ngày hôm nay / tương lai.
        if (tray.isNotEmpty &&
            !DateTime(day.year, day.month, day.day).isBefore(DateTime(state.now.year, state.now.month, state.now.day)))
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: () => showScheduleSuggestions(context, day),
                icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                label: Text('${state.petIsMain ? (state.pet?.name ?? 'Tròn') : 'Gợi ý'} xếp lịch (${tray.length} việc chưa xếp)'),
              ),
            ),
          ),
        SectionHeader(
          'Dòng thời gian',
          icon: Icons.view_timeline_rounded,
          trailing: firstHour > 0
              ? TextButton(onPressed: () => setState(() => _showEarly = true), child: Text('Hiện 0–$firstHour giờ'))
              : null,
        ),
        LayoutBuilder(
          builder: (context, c) {
            // 5.2: sự kiện lịch máy nằm ở làn riêng bên phải, khối việc nhường chỗ.
            final lane = timedEvents.isEmpty ? 0.0 : (c.maxWidth - _gutter) * .32;
            final width = c.maxWidth - _gutter - lane;
            final top0 = firstHour * hourH;
            // Một vùng thả cho cả dòng thời gian (kể cả khi trỏ lên khối khác):
            // mép trên của thứ đang kéo quyết định giờ bắt đầu, bước 30 phút.
            int slotAt(Offset global) {
              final box = _timelineKey.currentContext?.findRenderObject() as RenderBox?;
              if (box == null) return firstHour * 2;
              final y = box.globalToLocal(global).dy + top0;
              return (y / (hourH / 2)).floor().clamp(firstHour * 2, 47);
            }

            void hover(DragTargetDetails<Task> d) {
              final slot = slotAt(d.offset);
              if (slot == _hoverSlot) return;
              final at = DateTime(day.year, day.month, day.day, slot ~/ 2, (slot % 2) * 30);
              final dur = d.data.durationMin > 0 ? d.data.durationMin : 30;
              final clash = state.overlapsWith(
                d.data,
                start: at,
                end: at.add(Duration(minutes: dur)),
              );
              setState(() {
                _hoverSlot = slot;
                _hoverClash = clash.isEmpty ? null : clash.first.title;
              });
              _dragClash.value = _hoverClash;
            }

            return DragTarget<Task>(
              onWillAcceptWithDetails: (d) {
                hover(d);
                return true;
              },
              onMove: hover,
              onLeave: (_) => setState(() => _hoverSlot = _hoverClash = _dragClash.value = null),
              onAcceptWithDetails: (d) {
                final slot = slotAt(d.offset);
                setState(() => _hoverSlot = _hoverClash = _dragClash.value = null);
                final at = DateTime(day.year, day.month, day.day, slot ~/ 2, (slot % 2) * 30);
                final a = TaskActions(context);
                d.data.dueAt == null ? a.scheduleAt(d.data, at) : a.moveStart(d.data, at);
              },
              builder: (context, _, _) => SizedBox(
                key: _timelineKey,
                height: hourH * (24 - firstHour),
                child: Stack(
                  children: [
                    // Ô giờ: chạm để thêm, thả khối để dời (mỗi ô 30 phút).
                    for (var slot = firstHour * 2; slot < 48; slot++)
                      Positioned(
                        key: slot == math.max(_startHour, firstHour) * 2 ? _startKey : null,
                        top: slot * hourH / 2 - top0,
                        left: 0,
                        right: 0,
                        height: hourH / 2,
                        child: _slot(context, state, slot, hourH),
                      ),
                    for (final (e, col, cols) in layoutEventLane(timedEvents))
                      () {
                        final dayEnd = DateTime(day.year, day.month, day.day + 1);
                        final endT = e.end.isAfter(dayEnd) ? dayEnd : e.end;
                        final h = math.max(endT.difference(e.start).inMinutes / 60 * hourH, 28.0);
                        final colW = lane / cols;
                        return Positioned(
                          top: (e.start.hour + e.start.minute / 60) * hourH - top0,
                          left: _gutter + width + col * colW + 2,
                          width: colW - 4,
                          height: h - 2,
                          child: DeviceEventBlock(event: e, day: day, height: h - 2),
                        );
                      }(),
                    ..._positioned(context, blocks, width, hourH, day, top0),
                    ..._freeGapPills(context, blocks, width, hourH, day, top0, textScale),
                    if (isSameDay(state.now, day)) NowLine(hourH: hourH, top0: top0),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
    // Cảnh báo trùng giờ nằm cố định trên cùng (không cuộn mất); chữ phóng to
    // thì để trong danh sách cho đủ chỗ.
    return Column(
      children: [
        if (clashes > 0 && textScale <= 1.3)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xs),
            child: InfoBanner(
              tone: Tone.warning,
              icon: Icons.layers_rounded,
              text: '$clashes khung giờ bị trùng trong ngày. Kéo khối sang giờ khác hoặc chạm vào khối để dời.',
            ),
          ),
        Expanded(child: list),
        if (tray.isNotEmpty) UnscheduledTray(tasks: tray, day: day),
      ],
    );
  }

  Widget _slot(BuildContext context, AppState state, int slot, double hourH) {
    final day = widget.day;
    final at = DateTime(day.year, day.month, day.day, slot ~/ 2, (slot % 2) * 30);
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: _gutter,
          child: slot.isEven &&
                  !(isSameDay(state.now, day) && at.difference(state.now).inMinutes.abs() < 16)
              ? Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatTime(at),
                        maxLines: 1,
                        softWrap: false,
                        style: context.text.labelSmall?.copyWith(color: context.status.subtle),
                      ),
                    ),
                  ),
                )
              : null,
        ),
        Expanded(
          child: Semantics(
            button: true,
            label: 'Thêm việc lúc ${formatTime(at)}',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => showQuickAdd(context, day: day, at: at),
              child: Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: Gap.sm),
                decoration: BoxDecoration(
                  color: _hoverSlot == slot
                      ? (_hoverClash != null ? context.status.high.withValues(alpha: .16) : colors.primary.withValues(alpha: .12))
                      : null,
                  border: Border(
                    top: BorderSide(
                      color: colors.outlineVariant.withValues(alpha: slot.isEven ? 1 : .4),
                      width: slot.isEven ? 1 : .5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Gợi ý "Khoảng trống rảnh" kiểu Structured giữa các khối giờ (từ 45 phút trở lên).
  List<Widget> _freeGapPills(
    BuildContext context,
    List<Task> blocks,
    double width,
    double hourH,
    DateTime day,
    double top0,
    double textScale,
  ) {
    if (blocks.length < 2 || textScale > 1.4 || width < 170) return const [];
    final sorted = [...blocks]..sort((a, b) => a.startAt!.compareTo(b.startAt!));
    final out = <Widget>[];
    final colors = context.colors;
    var cursorEnd = sorted.first.dueAt!;
    for (var i = 1; i < sorted.length; i++) {
      final nextStart = sorted[i].startAt!;
      final gapMin = nextStart.difference(cursorEnd).inMinutes;
      if (gapMin >= 45 && cursorEnd.hour >= 6 && nextStart.hour < 24) {
        final midMin = cursorEnd.hour * 60 + cursorEnd.minute + gapMin / 2;
        final top = (midMin / 60) * hourH - top0 - 15;
        final at = cursorEnd;
        if (top >= 0) {
          out.add(Positioned(
            top: top,
            left: _gutter + 8,
            width: math.min(width - 16, 230),
            height: 30,
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => showQuickAdd(context, day: day, at: at),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow.withValues(alpha: .9),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: context.brand.mint.withValues(alpha: .55)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.add_circle_outline_rounded, size: 14, color: context.brand.mint),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Trống ${formatDuration(gapMin)} · Chèn việc',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelSmall?.copyWith(color: context.status.subtle, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ));
        }
      }
      if (sorted[i].dueAt!.isAfter(cursorEnd)) cursorEnd = sorted[i].dueAt!;
    }
    return out;
  }

  /// Xếp các khối trùng giờ thành cột cạnh nhau.
  List<Widget> _positioned(BuildContext context, List<Task> blocks, double width, double hourH, DateTime day, double top0) {
    final out = <Widget>[];
    var i = 0;
    while (i < blocks.length) {
      // Một cụm: các khối nối tiếp nhau có trùng giờ.
      final cluster = <Task>[blocks[i]];
      var end = blocks[i].dueAt!;
      var j = i + 1;
      while (j < blocks.length && blocks[j].startAt!.isBefore(end)) {
        cluster.add(blocks[j]);
        if (blocks[j].dueAt!.isAfter(end)) end = blocks[j].dueAt!;
        j++;
      }
      final colEnds = <DateTime>[];
      final colOf = <Task, int>{};
      for (final t in cluster) {
        var c = colEnds.indexWhere((e) => !e.isAfter(t.startAt!));
        if (c == -1) {
          colEnds.add(t.dueAt!);
          c = colEnds.length - 1;
        } else {
          colEnds[c] = t.dueAt!;
        }
        colOf[t] = c;
      }
      final cols = colEnds.length;
      final colW = width / cols;
      for (final t in cluster) {
        final start = t.startAt!;
        final dayEnd = DateTime(day.year, day.month, day.day + 1);
        final endT = t.dueAt!.isAfter(dayEnd) ? dayEnd : t.dueAt!;
        final top = (start.hour + start.minute / 60) * hourH - top0;
        final h = math.max(endT.difference(start).inMinutes / 60 * hourH, 28.0);
        out.add(
          Positioned(
            top: top,
            left: _gutter + colOf[t]! * colW + 2,
            width: colW - 4,
            height: h - 2,
            child: _Block(task: t, height: h - 2, width: colW - 4, clash: cols > 1, hourH: hourH),
          ),
        );
      }
      i = j;
    }
    return out;
  }

  DateTime? _firstClash(List<Task> blocks) {
    for (var a = 0; a < blocks.length; a++) {
      for (var b = a + 1; b < blocks.length; b++) {
        if (blocks[b].startAt!.isBefore(blocks[a].dueAt!) && blocks[b].dueAt!.isAfter(blocks[a].startAt!)) {
          return blocks[b].startAt!;
        }
      }
    }
    return null;
  }

  int _clashCount(List<Task> blocks) {
    var n = 0;
    for (var a = 0; a < blocks.length; a++) {
      for (var b = a + 1; b < blocks.length; b++) {
        if (blocks[b].startAt!.isBefore(blocks[a].dueAt!) && blocks[b].dueAt!.isAfter(blocks[a].startAt!)) n++;
      }
    }
    return n;
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.task, required this.height, required this.width, required this.clash, this.hourH});
  final Task task;
  final double height;
  final double width;
  final bool clash;
  final double? hourH; // Có thì cho kéo mép dưới để đổi thời lượng.

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final list = context.select<AppState, TaskList?>((s) => s.listById(task.listId));
    final accent = list == null ? colors.primary : Color(list.color);
    final bg = task.done
        ? colors.surfaceContainerHighest
        : (list == null ? colors.primaryContainer : Color.alphaBlend(accent.withValues(alpha: .20), colors.surfaceContainerLowest));
    final fg = task.done ? context.status.subtle : (list == null ? colors.onPrimaryContainer : colors.onSurface);
    final time = '${formatTime(task.startAt!)}–${formatTime(task.dueAt!)}';
    final barColor = clash ? context.status.high : accent;
    final card = Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md - 2),
        side: BorderSide(color: barColor.withValues(alpha: task.done ? .2 : .42)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 4, 6, 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExcludeSemantics(
              child: Container(
                width: 3.5,
                decoration: BoxDecoration(color: barColor, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Align(
                alignment: Alignment.topLeft,
                child: ClipRect(
                  child: Text(
                    height < 44 ? '${task.title} · $time' : '${task.title}\n$time',
                    maxLines: height < 44 ? 1 : (height / 20).floor().clamp(2, 6),
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelMedium?.copyWith(color: fg, decoration: task.done ? TextDecoration.lineThrough : null),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      label:
          '${task.title}, $time${list == null ? '' : ', ${list.name}'}${task.done ? ', đã xong' : ''}'
          '${clash ? ', trùng giờ' : ''}. Chạm để xem thao tác.',
      excludeSemantics: true,
      child: LongPressDraggable<Task>(
        data: task,
        maxSimultaneousDrags: task.done ? 0 : 1,
        feedback: _withClashHint(
          SizedBox(
            width: width,
            height: height,
            child: Opacity(opacity: .85, child: card),
          ),
        ),
        onDragEnd: (_) => _dragClash.value = null,
        childWhenDragging: Opacity(opacity: .3, child: card),
        child: Stack(
          children: [
            Positioned.fill(
              child: InkWell(onTap: () => _actions(context), child: card),
            ),
            if (hourH != null && !task.done && height >= 36)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 14,
                child: _ResizeHandle(
                  minutes: task.durationMin,
                  perPixel: 60 / hourH!,
                  onEnd: (m) => TaskActions(context).setDuration(task, m),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Nút thay cho kéo thả: mở, dời giờ, đánh dấu xong.
  Future<void> _actions(BuildContext context) async {
    final actions = TaskActions(context);
    final v = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text('${formatDue(task.startAt)}–${formatTime(task.dueAt!)}'),
            ),
            ListTile(
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('Mở chi tiết'),
              onTap: () => Navigator.pop(ctx, 'open'),
            ),
            if (!task.done)
              ListTile(
                leading: const Icon(Icons.schedule_rounded),
                title: const Text('Đổi giờ bắt đầu…'),
                onTap: () => Navigator.pop(ctx, 'time'),
              ),
            if (!task.done)
              ListTile(
                leading: const Icon(Icons.timelapse_rounded),
                title: const Text('Đổi thời lượng…'),
                onTap: () => Navigator.pop(ctx, 'length'),
              ),
            ListTile(
              leading: Icon(task.done ? Icons.undo_rounded : Icons.check_circle_outline_rounded),
              title: Text(task.done ? 'Chuyển về chưa xong' : 'Đánh dấu xong'),
              onTap: () => Navigator.pop(ctx, 'done'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (v) {
      case 'open':
        await openTaskEditor(context, task);
      case 'done':
        await actions.toggleDone(task);
      case 'length':
        final m = await showModalBottomSheet<int>(
          context: context,
          sheetAnimationStyle: context.sheetMotion,
          useSafeArea: true,
          builder: (ctx) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ListTile(title: Text('Thời lượng')),
                  for (final m in const [15, 30, 45, 60, 90, 120, 180])
                    ListTile(
                      title: Text(formatDuration(m)),
                      trailing: m == task.durationMin ? const Icon(Icons.check_rounded) : null,
                      onTap: () => Navigator.pop(ctx, m),
                    ),
                ],
              ),
            ),
          ),
        );
        if (m != null && context.mounted) await actions.setDuration(task, m);
      case 'time':
        final s = task.startAt!;
        final t = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(hour: s.hour, minute: s.minute),
        );
        if (t != null && context.mounted) {
          await actions.moveStart(task, DateTime(s.year, s.month, s.day, t.hour, t.minute));
        }
    }
  }
}

// ---------------- Tuần ----------------

class _WeekView extends StatelessWidget {
  const _WeekView({required this.day, required this.onOpenDay});
  final DateTime day;
  final ValueChanged<DateTime> onOpenDay;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final week = startOfWeek(day);
    return LayoutBuilder(
      builder: (context, c) {
        // Đủ rộng (máy tính bảng, xoay ngang): cột thời gian cho 7 ngày.
        if (c.maxWidth >= weekGridMinWidth && MediaQuery.textScalerOf(context).scale(1) <= 1.3) {
          return _WeekGrid(week: week, onOpenDay: onOpenDay);
        }
        return _list(context, state, week);
      },
    );
  }

  Widget _list(BuildContext context, AppState state, DateTime week) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.fabClearance),
      children: [
        for (var i = 0; i < 7; i++) ...[
          _dayHeader(context, state, DateTime(week.year, week.month, week.day + i)),
          ...() {
            final d = DateTime(week.year, week.month, week.day + i);
            final items = state.tasksOn(d);
            final events = state.eventsOn(d);
            if (items.isEmpty && events.isEmpty) {
              return [
                Padding(
                  padding: const EdgeInsets.only(left: Gap.sm, bottom: Gap.xs),
                  child: Text('Trống', style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                ),
              ];
            }
            return [
              for (final e in events) DeviceEventRow(event: e, day: d),
              for (final t in items) _AgendaRow(task: t),
            ];
          }(),
        ],
      ],
    );
  }

  Widget _dayHeader(BuildContext context, AppState state, DateTime d) {
    final today = isSameDay(d, state.now);
    return Padding(
      padding: const EdgeInsets.only(top: Gap.md),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                '${formatLongDate(d)}${today ? ' · Hôm nay' : ''}',
                style: context.text.titleSmall?.copyWith(color: today ? context.colors.primary : null),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Thêm việc ngày ${d.day}/${d.month}',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => showQuickAdd(context, day: d),
          ),
          IconButton(
            tooltip: 'Xem dòng thời gian ngày ${d.day}/${d.month}',
            icon: const Icon(Icons.view_timeline_rounded),
            onPressed: () => onOpenDay(d),
          ),
        ],
      ),
    );
  }
}

/// Bề rộng tối thiểu để lịch tuần hiện dạng cột thời gian.
const weekGridMinWidth = 600.0;

/// Lịch tuần dạng cột: mỗi ngày một cột, khối giờ tô màu theo danh sách,
/// hạn chót là cờ nhỏ, có vạch giờ hiện tại và cảnh báo trùng giờ.
/// Giữ và kéo khối sang ô khác để dời; chạm khối để có nút dời giờ.
class _WeekGrid extends StatefulWidget {
  const _WeekGrid({required this.week, required this.onOpenDay});
  final DateTime week;
  final ValueChanged<DateTime> onOpenDay;
  @override
  State<_WeekGrid> createState() => _WeekGridState();
}

class _WeekGridState extends State<_WeekGrid> {
  static const firstHour = 6;
  static const hourH = 52.0;
  (int, int)? _hover;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final colors = context.colors;
    final days = [for (var i = 0; i < 7; i++) DateTime(widget.week.year, widget.week.month, widget.week.day + i)];
    var clashes = 0;
    final perDay = <List<Task>>[];
    for (final d in days) {
      final blocks = state.tasksOn(d).where((t) => t.isBlock && isSameDay(t.startAt!, d) && !t.done).toList();
      for (var a = 0; a < blocks.length; a++) {
        for (var b = a + 1; b < blocks.length; b++) {
          if (blocks[b].startAt!.isBefore(blocks[a].dueAt!) && blocks[b].dueAt!.isAfter(blocks[a].startAt!)) clashes++;
        }
      }
      perDay.add(state.tasksOn(d));
    }
    // 5.3: sự kiện lịch máy trên lưới tuần (máy tính bảng): sự kiện có giờ nằm
    // ở làn hẹp bên phải mỗi cột, sự kiện cả ngày ghi dưới ngày.
    final events = [for (final d in days) state.eventsOn(d)];
    final timed = [
      for (var i = 0; i < 7; i++)
        events[i].where((e) => e.timedOn(days[i]) && e.end.isAfter(DateTime(days[i].year, days[i].month, days[i].day, firstHour))).toList(),
    ];
    final allDay = [for (var i = 0; i < 7; i++) events[i].where((e) => !e.timedOn(days[i])).toList()];
    return Column(
      children: [
        if (clashes > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
            child: InfoBanner(tone: Tone.warning, icon: Icons.layers_rounded, text: '$clashes khung giờ bị trùng trong tuần.'),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gap.page),
          child: Row(
            children: [
              const SizedBox(width: _gutter),
              for (final d in days)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Radii.sm),
                    onTap: () => widget.onOpenDay(d),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(_dow[d.weekday - 1], style: context.text.labelMedium),
                          Text(
                            '${d.day}',
                            style: context.text.titleSmall?.copyWith(
                              color: isSameDay(d, state.now) ? colors.primary : null,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (allDay[days.indexOf(d)] case final ev when ev.isNotEmpty)
                            Text(
                              ev.length == 1 ? ev.first.title : '${ev.length} sự kiện',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.labelSmall?.copyWith(color: eventColor(context, ev.first)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.fabClearance),
            child: LayoutBuilder(
              builder: (context, c) {
                final colW = (c.maxWidth - _gutter) / 7;
                final top0 = firstHour * hourH;
                return SizedBox(
                  height: (24 - firstHour) * hourH,
                  child: Stack(
                    children: [
                      for (var h = firstHour; h < 24; h++)
                        Positioned(
                          top: h * hourH - top0,
                          left: 0,
                          width: _gutter,
                          child: Text(
                            '${h.toString().padLeft(2, '0')}:00',
                            style: context.text.labelSmall?.copyWith(color: context.status.subtle),
                          ),
                        ),
                      for (var di = 0; di < 7; di++)
                        for (var h = firstHour; h < 24; h++)
                          Positioned(
                            top: h * hourH - top0,
                            left: _gutter + di * colW,
                            width: colW,
                            height: hourH,
                            child: _cell(context, days[di], h, di),
                          ),
                      if (days.any((d) => isSameDay(d, state.now)) && state.now.hour >= firstHour)
                        Positioned(
                          top: (state.now.hour + state.now.minute / 60) * hourH - top0 - 1,
                          left: _gutter + (state.now.weekday - 1) * colW,
                          width: colW,
                          child: IgnorePointer(child: Container(height: 2, color: colors.error)),
                        ),
                      for (var di = 0; di < 7; di++)
                        for (final (e, col, cols) in layoutEventLane(timed[di]))
                          () {
                            final lane = colW * .35;
                            final dayStart = DateTime(days[di].year, days[di].month, days[di].day, firstHour);
                            final dayEnd = DateTime(days[di].year, days[di].month, days[di].day + 1);
                            final start = e.start.isBefore(dayStart) ? dayStart : e.start;
                            final end = e.end.isAfter(dayEnd) ? dayEnd : e.end;
                            final h = math.max(end.difference(start).inMinutes / 60 * hourH, 24.0);
                            final w = lane / cols;
                            return Positioned(
                              top: (start.hour + start.minute / 60) * hourH - top0,
                              left: _gutter + di * colW + colW - lane + col * w,
                              width: w - 2,
                              height: h - 2,
                              child: DeviceEventBlock(event: e, day: days[di], height: h - 2),
                            );
                          }(),
                      for (var di = 0; di < 7; di++)
                        ...() {
                          final availW = colW - (timed[di].isEmpty ? 0 : colW * .35) - 4;
                          final colLeft = _gutter + di * colW + 2;
                          final blockBands = <(double, double)>[];
                          final children = <Widget>[];
                          for (final t in perDay[di]) {
                            if (t.isBlock &&
                                isSameDay(t.startAt!, days[di]) &&
                                (t.dueAt!.hour >= firstHour || !isSameDay(t.dueAt!, days[di]))) {
                              final start = t.startAt!.hour < firstHour
                                  ? DateTime(days[di].year, days[di].month, days[di].day, firstHour)
                                  : t.startAt!;
                              final end = isSameDay(t.dueAt!, days[di])
                                  ? t.dueAt!
                                  : DateTime(days[di].year, days[di].month, days[di].day, 23, 59);
                              final bTop = (start.hour + start.minute / 60) * hourH - top0;
                              final h = math.max(end.difference(start).inMinutes / 60 * hourH, 24.0);
                              final clash = state.overlapsWith(t).isNotEmpty && !t.done;
                              blockBands.add((bTop, bTop + h));
                              children.add(Positioned(
                                top: bTop,
                                left: colLeft,
                                width: availW,
                                height: h - 2,
                                child: _Block(task: t, height: h - 2, width: availW, clash: clash),
                              ));
                            }
                          }
                          final placedFlags = <double>[];
                          for (final t in perDay[di]) {
                            if (!t.isBlock && t.dueAt != null && t.dueAt!.hour >= firstHour) {
                              var fTop = (t.dueAt!.hour + t.dueAt!.minute / 60) * hourH - top0 - 10;
                              var fLeft = colLeft;
                              var fWidth = availW;
                              // Tránh đè lên dòng tiêu đề đầu của khối thời gian cùng khung giờ.
                              for (final (bTop, bBot) in blockBands) {
                                final overlapsTop = fTop + 22 > bTop && fTop < bTop + 26;
                                final insideBlock = fTop + 22 > bTop && fTop < bBot;
                                if (overlapsTop && bTop >= 24) {
                                  fTop = bTop - 24;
                                } else if (insideBlock) {
                                  fLeft = colLeft + availW * .44;
                                  fWidth = availW * .56;
                                }
                              }
                              while (placedFlags.any((y) => (y - fTop).abs() < 22)) {
                                fTop = math.max(0.0, fTop - 23);
                                if (fTop == 0) break;
                              }
                              placedFlags.add(fTop);
                              children.add(Positioned(
                                top: fTop,
                                left: fLeft,
                                width: fWidth,
                                height: 22,
                                child: _Flag(task: t),
                              ));
                            }
                          }
                          return children;
                        }(),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _cell(BuildContext context, DateTime d, int hour, int di) {
    final at = DateTime(d.year, d.month, d.day, hour);
    final colors = context.colors;
    return DragTarget<Task>(
      onWillAcceptWithDetails: (_) {
        setState(() => _hover = (di, hour));
        return true;
      },
      onLeave: (_) => setState(() => _hover = null),
      onAcceptWithDetails: (det) {
        setState(() => _hover = null);
        final a = TaskActions(context);
        det.data.dueAt == null ? a.scheduleAt(det.data, at) : a.moveStart(det.data, at);
      },
      builder: (context, _, _) => Semantics(
        button: true,
        label: 'Thêm việc ${formatLongDate(d).toLowerCase()} lúc ${formatTime(at)}',
        excludeSemantics: true,
        child: InkWell(
          onTap: () => showQuickAdd(context, day: d, at: at),
          child: Container(
            decoration: BoxDecoration(
              color: _hover == (di, hour) ? colors.primary.withValues(alpha: .12) : null,
              border: Border(
                top: BorderSide(color: colors.outlineVariant, width: .6),
                left: BorderSide(color: colors.outlineVariant.withValues(alpha: .6), width: .6),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

const _dow = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// Cờ hạn chót trên lịch tuần dạng cột.
class _Flag extends StatelessWidget {
  const _Flag({required this.task});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final colors = context.colors;
    final overdue = task.overdueAt(state.now);
    final color = task.done ? context.status.done : (overdue ? colors.error : colors.primary);
    return Semantics(
      button: true,
      label:
          '${task.title}, hạn ${formatTime(task.dueAt!)}${task.done
              ? ', đã xong'
              : overdue
              ? ', quá hạn'
              : ''}',
      excludeSemantics: true,
      child: Material(
        color: colors.surfaceContainerLowest,
        shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: .6))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => openTaskEditor(context, task),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Icon(Icons.flag_rounded, size: 14, color: color),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(task.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.labelSmall),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- Tháng ----------------

class _MonthView extends StatelessWidget {
  const _MonthView({required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final first = DateTime(day.year, day.month, 1);
    final gridStart = startOfWeek(first);
    final colors = context.colors;
    final items = state.tasksOn(day);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.fabClearance),
      children: [
        Row(
          children: [
            for (final w in const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'])
              Expanded(
                child: Center(
                  child: Text(w, style: context.text.labelSmall?.copyWith(color: context.status.subtle)),
                ),
              ),
          ],
        ),
        for (var w = 0; w < 6; w++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: () {
                    final d = DateTime(gridStart.year, gridStart.month, gridStart.day + w * 7 + i);
                    final inMonth = d.month == day.month;
                    final sel = isSameDay(d, day);
                    final today = isSameDay(d, state.now);
                    final dayTasks = state.tasksOn(d);
                    final open = dayTasks.where((t) => !t.done).length;
                    final overdue = dayTasks.any((t) => t.overdueAt(state.now));
                    final eventCount = state.eventsOn(d).length;
                    return Semantics(
                      selected: sel,
                      button: true,
                      label: '${formatLongDate(d)}${open > 0 ? ', $open việc chưa xong' : ''}${overdue ? ', có việc quá hạn' : ''}'
                          '${eventCount > 0 ? ', $eventCount sự kiện lịch máy' : ''}',
                      excludeSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Radii.md),
                        onTap: () => state.selectDay(d),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 52),
                          margin: const EdgeInsets.all(1),
                          decoration: BoxDecoration(
                            color: sel ? colors.primary : null,
                            borderRadius: BorderRadius.circular(Radii.md),
                            border: today && !sel ? Border.all(color: colors.primary, width: 1.5) : null,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FittedBox(
                                child: Text(
                                  '${d.day}',
                                  style: context.text.bodyMedium?.copyWith(
                                    color: sel ? colors.onPrimary : (inMonth ? colors.onSurface : context.status.subtle),
                                    fontWeight: today ? FontWeight.w700 : null,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (var k = 0; k < math.min(open, eventCount > 0 ? 2 : 3); k++)
                                    Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(horizontal: 1),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: sel ? colors.onPrimary : (overdue ? colors.error : colors.primary),
                                      ),
                                    ),
                                  // 5.2: có sự kiện lịch máy: một chấm vuông màu khác.
                                  if (eventCount > 0)
                                    Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(horizontal: 1),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(1),
                                        color: sel ? colors.onPrimary : colors.tertiary,
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }(),
                ),
            ],
          ),
        SectionHeader(formatLongDate(day), count: items.length, icon: Icons.event_note_rounded),
        for (final e in state.eventsOn(day)) DeviceEventRow(event: e, day: day),
        if (items.isEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => showQuickAdd(context, day: day),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Thêm việc cho ngày này'),
            ),
          ),
        for (final t in items) TaskTile(task: t, showDate: false),
      ],
    );
  }
}

/// Dòng gọn trong lịch tuần: giờ (khung giờ) hoặc hạn chót, tên, trạng thái.
class _AgendaRow extends StatelessWidget {
  const _AgendaRow({required this.task});
  final Task task;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final colors = context.colors;
    final overdue = task.overdueAt(state.now);
    final (icon, timeText) = task.isBlock
        ? (Icons.schedule_rounded, '${formatTime(task.startAt!)}–${formatTime(task.dueAt!)}')
        : (Icons.flag_rounded, 'Hạn ${formatTime(task.dueAt!)}');
    final color = task.done ? context.status.done : (overdue ? colors.error : colors.primary);
    return Semantics(
      button: true,
      label:
          '${task.title}, ${task.isBlock ? timeText : timeText.toLowerCase()}'
          '${task.done
              ? ', đã xong'
              : overdue
              ? ', quá hạn'
              : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => openTaskEditor(context, task),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: Gap.xs),
            child: Row(
              children: [
                Icon(task.done ? Icons.check_circle_rounded : icon, size: 18, color: color),
                const SizedBox(width: Gap.sm),
                // 5.2: giờ và tên chung một đoạn chữ, chữ 200% ở màn 320dp không tràn.
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: timeText, style: context.text.labelLarge?.copyWith(color: color)),
                      const TextSpan(text: '   '),
                      TextSpan(
                        text: task.title,
                        style: context.text.bodyMedium?.copyWith(
                          decoration: task.done ? TextDecoration.lineThrough : null,
                          color: task.done ? context.status.subtle : null,
                        ),
                      ),
                    ]),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Mép dưới của khối: kéo lên / xuống để đổi thời lượng (bước 15 phút).
class _ResizeHandle extends StatefulWidget {
  const _ResizeHandle({required this.minutes, required this.perPixel, required this.onEnd});
  final int minutes;
  final double perPixel; // Phút cho mỗi điểm ảnh.
  final ValueChanged<int> onEnd;

  @override
  State<_ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<_ResizeHandle> {
  double _dy = 0;
  bool _dragging = false;

  int get _value {
    final raw = widget.minutes + _dy * widget.perPixel;
    return math.max(15, (raw / 15).round() * 15);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: 'Kéo để đổi thời lượng',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => setState(() {
          _dragging = true;
          _dy = 0;
        }),
        onVerticalDragUpdate: (d) => setState(() => _dy += d.delta.dy),
        onVerticalDragEnd: (_) {
          final v = _value;
          setState(() => _dragging = false);
          widget.onEnd(v);
        },
        onVerticalDragCancel: () => setState(() => _dragging = false),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: 28,
              height: 4,
              decoration: BoxDecoration(color: colors.onSurfaceVariant.withValues(alpha: .5), borderRadius: BorderRadius.circular(2)),
            ),
            if (_dragging)
              Positioned(
                top: -26,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: colors.inverseSurface, borderRadius: BorderRadius.circular(Radii.sm)),
                  child: Text(formatDuration(_value), style: TextStyle(color: colors.onInverseSurface, fontSize: 12)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Khay "Chưa xếp lịch": giữ và kéo việc vào một giờ, chạm để chọn giờ hoặc thu gọn khi màn thấp.
class UnscheduledTray extends StatefulWidget {
  const UnscheduledTray({super.key, required this.tasks, required this.day});
  final List<Task> tasks;
  final DateTime day;

  @override
  State<UnscheduledTray> createState() => _UnscheduledTrayState();
}

class _UnscheduledTrayState extends State<UnscheduledTray> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final tasks = widget.tasks;
    final day = widget.day;
    final colors = context.colors;
    final now = context.select<AppState, DateTime>((s) => s.now);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final compact = scale > 1.35 || MediaQuery.sizeOf(context).height < 680;
    final narrowBig = scale > 1.4 && MediaQuery.sizeOf(context).width < 400;
    final showSuggest = !day.isBefore(DateTime(now.year, now.month, now.day));
    final suggestBtn = FilledButton.tonalIcon(
      onPressed: () => showScheduleSuggestions(context, day),
      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
      label: const Text('Gợi ý xếp'),
    );
    return Material(
      color: colors.surfaceContainer,
      elevation: 2,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, 0, Gap.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      hint: 'Giữ và kéo một việc vào một giờ, hoặc chạm vào việc để chọn giờ',
                      child: Text(
                        'Chưa xếp lịch (${tasks.length}) · kéo vào giờ hoặc chạm',
                        maxLines: _collapsed ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.labelMedium,
                      ),
                    ),
                  ),
                  if (showSuggest && !_collapsed && !narrowBig)
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.xs),
                      child: suggestBtn,
                    ),
                  if (compact)
                    IconButton(
                      tooltip: _collapsed ? 'Mở rộng khay chưa xếp lịch' : 'Thu gọn khay chưa xếp lịch',
                      icon: Icon(_collapsed ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                      onPressed: () => setState(() => _collapsed = !_collapsed),
                    ),
                ],
              ),
              if (!_collapsed) ...[
                const SizedBox(height: Gap.xs),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(right: Gap.page),
                  child: Row(
                    children: [
                      if (showSuggest && narrowBig) ...[
                        suggestBtn,
                        const SizedBox(width: Gap.sm),
                      ],
                      for (var i = 0; i < tasks.length; i++) ...[
                        if (i > 0) const SizedBox(width: Gap.sm),
                        Builder(builder: (context) {
                          final t = tasks[i];
                          final chip = ActionChip(
                            avatar: const Icon(Icons.drag_indicator_rounded, size: 18),
                            label: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 160),
                              child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                            // Không dùng tooltip: nhấn giữ của tooltip tranh với nhấn giữ để kéo.
                            onPressed: () => TaskActions(context).pickSlot(t, day),
                          );
                          return LongPressDraggable<Task>(
                            data: t,
                            hapticFeedbackOnStart: true,
                            feedback: _withClashHint(Material(color: Colors.transparent, child: chip)),
                            onDragEnd: (_) => _dragClash.value = null,
                            childWhenDragging: Opacity(opacity: .3, child: chip),
                            child: chip,
                          );
                        }),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Vạch "bây giờ" trên dòng thời gian: tự dời mỗi phút (chỉ vẽ lại chính nó),
/// có nhãn giờ ở lề trái.
class NowLine extends StatefulWidget {
  const NowLine({super.key, required this.hourH, required this.top0});
  final double hourH;
  final double top0;

  @override
  State<NowLine> createState() => _NowLineState();
}

class _NowLineState extends State<NowLine> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  void _arm() {
    final now = context.read<AppState>().now;
    _timer = Timer(Duration(seconds: 60 - now.second), () {
      if (!mounted) return;
      setState(() {});
      _arm();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = context.read<AppState>().now;
    final c = context.colors.error;
    final top = (now.hour + now.minute / 60) * widget.hourH - widget.top0;
    return Positioned(
      top: top - 10,
      left: 0,
      right: 0,
      height: 20,
      child: IgnorePointer(
        child: Semantics(
          label: 'Bây giờ ${formatTime(now)}',
          child: Row(
            children: [
              Container(
                width: _gutter - 4,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(99)),
                child: Text(
                  formatTime(now),
                  style: context.text.labelSmall?.copyWith(color: context.colors.onError, fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(child: Container(height: 2, color: c)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bảng gợi ý xếp lịch: xem trước giờ đề xuất, bỏ chọn việc không muốn,
/// rồi "Xếp" (có Hoàn tác). Không đổi gì nếu bấm Huỷ.
Future<void> showScheduleSuggestions(BuildContext context, DateTime day) async {
  final state = context.read<AppState>();
  final sug = suggestSchedule(day: day, now: state.now, busy: state.tasks, candidates: state.unscheduled);
  final chosen = {for (final p in sug.placed) p.task.id!};
  final picks = await showModalBottomSheet<List<SlotSuggestion>>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xs),
                child: Text('Gợi ý xếp lịch · ${formatLongDate(day)}', style: ctx.text.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
                child: Text(
                  sug.isEmpty ? 'Không còn chỗ trống từ 8:00 đến 22:00 cho các việc chưa xếp lịch.' : 'Xếp vào chỗ trống từ 8:00 đến 22:00, chừa 10 phút giữa các việc. Việc ưu tiên cao xếp trước. Bỏ chọn việc bạn chưa muốn xếp.',
                  style: ctx.text.bodyMedium?.copyWith(color: ctx.status.subtle),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in sug.placed)
                      CheckboxListTile(
                        value: chosen.contains(p.task.id),
                        onChanged: (v) => setSheet(() => v == true ? chosen.add(p.task.id!) : chosen.remove(p.task.id)),
                        secondary: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(color: ctx.colors.primaryContainer, borderRadius: BorderRadius.circular(99)),
                          child: Text(
                            '${formatTime(p.start)}–${formatTime(p.end)}',
                            style: ctx.text.labelLarge?.copyWith(color: ctx.colors.onPrimaryContainer, fontWeight: FontWeight.w700),
                          ),
                        ),
                        title: Text(p.task.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          formatDuration(p.minutes) +
                              (p.task.priority == Priority.high ? ' · ưu tiên cao' : '') +
                              (p.task.durationMin > 0 ? '' : ' (mặc định)'),
                        ),
                      ),
                    if (sug.noRoom.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 0),
                        child: InfoBanner(
                          tone: Tone.warning,
                          icon: Icons.hourglass_empty_rounded,
                          text:
                              'Không đủ chỗ cho ${sug.noRoom.length} việc: ${sug.noRoom.map((t) => t.title).take(3).join(', ')}'
                              '${sug.noRoom.length > 3 ? '…' : ''}. Thử ngày khác hoặc rút ngắn việc.',
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
                    ),
                    const SizedBox(width: Gap.sm),
                    Expanded(
                      child: FilledButton(
                        onPressed: chosen.isEmpty
                            ? null
                            : () => Navigator.pop(ctx, [
                                for (final p in sug.placed)
                                  if (chosen.contains(p.task.id)) p,
                              ]),
                        child: Text(chosen.isEmpty ? 'Xếp' : 'Xếp ${chosen.length} việc'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (picks == null || picks.isEmpty || !context.mounted) return;
  await TaskActions(context).applySuggestions(picks);
}
