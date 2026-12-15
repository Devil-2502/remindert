import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/companion_models.dart';
import 'companion_corner.dart' show rewardNote;
import '../data/planner_models.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';

const _dayShort = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
const _dayLong = ['thứ Hai', 'thứ Ba', 'thứ Tư', 'thứ Năm', 'thứ Sáu', 'thứ Bảy', 'Chủ nhật'];

Future<void> openHabits(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HabitsScreen()));

Future<void> openHabitDetail(BuildContext context, Habit h) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => HabitDetail(habitId: h.id!)));

String habitValue(Habit h, int v) => h.kind == HabitKind.count ? '$v/${h.target} lần' : '$v/${h.target} phút';

String habitSchedule(Habit h) {
  if (h.daysMask == 0x7F) return 'Mỗi ngày';
  if (h.daysMask == 0x1F) return 'Thứ Hai – thứ Sáu';
  return [for (var i = 0; i < 7; i++) if (h.daysMask & (1 << i) != 0) _dayShort[i]].join(', ');
}

/// Danh sách thói quen.
class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final active = state.habits.where((h) => !h.paused).toList();
    final paused = state.habits.where((h) => h.paused).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Thói quen')),
      floatingActionButton: FloatingActionButton.extended(
        isExtended: MediaQuery.textScalerOf(context).scale(1) < 1.4,
        tooltip: 'Thêm thói quen',
        onPressed: () => editHabit(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm thói quen'),
      ),
      body: SafeArea(
        top: false,
        child: state.habits.isEmpty
            ? Center(
                child: SingleChildScrollView(
                  child: StateView(
                    kind: StateKind.empty,
                    icon: Icons.spa_rounded,
                    title: 'Chưa có thói quen nào',
                    message: 'Bắt đầu nhỏ: uống nước, đọc 10 trang sách, đi bộ 15 phút. '
                        'Ngày nghỉ theo lịch không làm đứt chuỗi.',
                    actionLabel: 'Tạo thói quen đầu tiên',
                    onAction: () => editHabit(context, null),
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.fabClearance),
                children: [
                  if (state.permission.notifications == false && state.habits.any((h) => h.reminderMinute != null))
                    const InfoBanner(
                      tone: Tone.warning,
                      icon: Icons.notifications_off_rounded,
                      text: 'Thông báo đang tắt nên thói quen sẽ không được nhắc.',
                    ),
                  for (final h in active) HabitCard(habit: h),
                  if (paused.isNotEmpty) ...[
                    SectionHeader('Đang tạm dừng', count: paused.length, icon: Icons.pause_circle_outline_rounded),
                    for (final h in paused) HabitCard(habit: h),
                  ],
                ],
              ),
      ),
    );
  }
}

/// Thẻ thói quen: tiến độ hôm nay, chuỗi, tuần này, nút ghi nhanh.
class HabitCard extends StatelessWidget {
  const HabitCard({super.key, required this.habit, this.dense = false, this.flat = false});
  final Habit habit;
  final bool dense;
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final h = habit;
    final s = state.statsOf(h);
    final color = Color(h.color);
    final scheduledToday = h.scheduledOn(state.now);
    final status = h.paused
        ? 'Đang tạm dừng'
        : s.doneToday
            ? 'Đã đạt hôm nay'
            : (scheduledToday ? habitValue(h, s.today) : 'Hôm nay là ngày nghỉ');
    final content = InkWell(
      borderRadius: BorderRadius.circular(flat ? Radii.md : Radii.lg),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => HabitDetail(habitId: h.id!))),
      child: Padding(
        padding: EdgeInsets.fromLTRB(flat ? Gap.sm : Gap.md, Gap.sm, Gap.xs, Gap.sm),
        child: Row(children: [
          Stack(alignment: Alignment.center, children: [
            SizedBox.square(
              dimension: 44,
              child: CircularProgressIndicator(
                value: (s.today / h.target).clamp(0, 1).toDouble(),
                strokeWidth: 4,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: color.withValues(alpha: .15),
              ),
            ),
            Icon(s.doneToday ? Icons.check_rounded : iconNamed(h.icon), color: color, size: 22),
          ]),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
              const SizedBox(height: 2),
              Wrap(spacing: Gap.md, runSpacing: 2, children: [
                MetaItem(
                    icon: s.doneToday ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    text: status,
                    color: s.doneToday ? context.status.done : null),
                if (!dense && s.streak > 0) MetaItem(icon: Icons.local_fire_department_rounded, text: 'Chuỗi ${s.streak} ngày'),
                if (!dense) MetaItem(icon: Icons.date_range_rounded, text: 'Tuần này ${s.weekLabel}'),
              ]),
              if (!dense && !flat) ...[
                const SizedBox(height: Gap.xs + 2),
                _WeekDots(habit: h, logs: state.logsOf(h), now: state.now, color: color),
              ],
            ]),
          ),
          if (!h.paused)
            IconButton(
              tooltip: h.kind == HabitKind.count ? 'Ghi thêm 1 lần cho ${h.name}' : 'Ghi thời gian cho ${h.name}',
              icon: Icon(h.kind == HabitKind.count ? Icons.add_circle_outline_rounded : Icons.more_time_rounded, color: color),
              onPressed: () => _quickLog(context, h),
            ),
        ]),
      ),
    );
    if (flat) return content;
    final dark = context.isDark;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 2 : Gap.xs),
      child: Material(
        color: dark ? context.colors.surfaceContainerLow : context.colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(
            color: s.doneToday
                ? color.withValues(alpha: dark ? .45 : .40)
                : context.colors.outlineVariant.withValues(alpha: dark ? .38 : .52),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: content,
      ),
    );
  }

  Future<void> _quickLog(BuildContext context, Habit h) => quickLogHabit(context, h);
}

/// Dải 7 chấm tiến độ trong tuần (T2 → CN) giúp nhìn chuỗi thói quen trong 1 liếc mắt.
class _WeekDots extends StatelessWidget {
  const _WeekDots({required this.habit, required this.logs, required this.now, required this.color});
  final Habit habit;
  final Map<int, int> logs;
  final DateTime now;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final todayK = dayKey(now);
    final colors = context.colors;
    return ExcludeSemantics(
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (var i = 0; i < 7; i++)
            () {
              final d = DateTime(monday.year, monday.month, monday.day + i);
              final k = dayKey(d);
              final val = logs[k] ?? 0;
              final done = val >= habit.target;
              final scheduled = habit.scheduledOn(d);
              final isToday = k == todayK;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done
                          ? color
                          : (scheduled ? color.withValues(alpha: .10) : colors.surfaceContainerHighest.withValues(alpha: .55)),
                      border: isToday
                          ? Border.all(color: color, width: 1.8)
                          : Border.all(color: done ? color : colors.outlineVariant.withValues(alpha: .4), width: 1),
                    ),
                    child: done
                        ? const Icon(Icons.check_rounded, size: 11, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _dayShort[i],
                    style: context.text.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                      color: isToday ? color : context.status.subtle,
                    ),
                  ),
                ],
              );
            }(),
        ],
      ),
    );
  }
}

/// Ghi nhanh một thói quen (dùng ở thẻ thói quen và khi chạm widget).
/// Thói quen tính phút luôn hỏi số phút trước; mọi lần ghi đều có Hoàn tác
/// đưa về đúng giá trị trước đó.
Future<void> quickLogHabit(BuildContext context, Habit h) async {
  final state = context.read<AppState>();
  final messenger = ScaffoldMessenger.of(context);
  int? minutes;
  if (h.kind == HabitKind.minutes) {
    minutes = await _askMinutes(context, h);
    if (minutes == null) return;
  }
  try {
    if (state.haptics) HapticFeedback.selectionClick();
    final (before, grant) = await state.logHabit(h, minutes: minutes);
    final s = state.statsOf(h);
    final note = rewardNote(state, grant, RewardSource.habit);
    final head = s.doneToday ? 'Đã đạt "${h.name}" hôm nay.' : 'Đã ghi "${h.name}": ${habitValue(h, s.today)}.';
    showMessage(messenger, note == null ? head : '$head $note',
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () => state.setHabitValue(h, state.now, before),
        ));
  } catch (e) {
    showMessage(messenger, friendlyError('ghi thói quen', e), error: true);
  }
}

Future<int?> _askMinutes(BuildContext context, Habit h) => showModalBottomSheet<int>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Đã làm bao lâu?', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: Gap.md),
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              for (final m in {5, 10, 15, 30, h.target}.toList()..sort())
                ActionChip(label: Text('$m phút'), onPressed: () => Navigator.pop(ctx, m)),
            ]),
          ]),
        ),
      ),
    );

/// Chi tiết: lịch sử 5 tuần (chạm để sửa), tạm dừng, sửa, xoá.
class HabitDetail extends StatelessWidget {
  const HabitDetail({super.key, required this.habitId});
  final int habitId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final h = state.habits.where((x) => x.id == habitId).firstOrNull;
    if (h == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: StateView(kind: StateKind.noResults, title: 'Thói quen này không còn nữa')),
      );
    }
    final s = state.statsOf(h);
    final logs = state.logsOf(h);
    final today = startOfDay(state.now);
    final firstWeek = startOfWeek(today).subtract(const Duration(days: 28));
    final color = Color(h.color);
    return Scaffold(
      appBar: AppBar(
        title: Text(h.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Sửa thói quen', icon: const Icon(Icons.edit_rounded), onPressed: () => editHabit(context, h)),
          PopupMenuButton<String>(
            tooltip: 'Thêm thao tác',
            onSelected: (v) async {
              if (v == 'pause') await state.saveHabit(h.copyWith(paused: !h.paused));
              if (v == 'delete' && context.mounted) await _confirmDelete(context, h);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'pause', child: Text(h.paused ? 'Tiếp tục thói quen' : 'Tạm dừng (không nhắc, không tính chuỗi)')),
              const PopupMenuItem(value: 'delete', child: Text('Xoá thói quen')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
          children: [
            if (h.paused)
              const Padding(
                padding: EdgeInsets.only(bottom: Gap.md),
                child: InfoBanner(tone: Tone.info, icon: Icons.pause_circle_outline_rounded, text: 'Thói quen đang tạm dừng: không nhắc.'),
              ),
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              _Stat(label: 'Hôm nay', value: habitValue(h, s.today)),
              _Stat(label: 'Chuỗi', value: '${s.streak} ngày'),
              _Stat(label: 'Tuần này (theo lịch)', value: '${s.weekDone}/${s.weekPlanned} ngày'),
              if (s.weekExtra > 0) _Stat(label: 'Làm thêm tuần này', value: '${s.weekExtra} ngày'),
              if (s.monthRate != null)
                _Stat(label: '30 ngày theo lịch', value: '${s.monthDone}/${s.monthPlanned} ngày'),
            ]),
            if (!h.paused && h.reminderMinute != null && !context.read<AppState>().habitReminders)
              const Padding(
                padding: EdgeInsets.only(top: Gap.md),
                child: InfoBanner(
                    tone: Tone.info,
                    icon: Icons.notifications_off_rounded,
                    text: 'Lời nhắc thói quen đang tắt trong Cài đặt.'),
              ),
            const SizedBox(height: Gap.lg),
            Text('${habitSchedule(h)}'
                '${h.reminderMinute == null ? ' · Không nhắc' : ' · Nhắc lúc ${formatTime(DateTime(2000, 1, 1, h.reminderMinute! ~/ 60, h.reminderMinute! % 60))}'}',
                style: context.text.bodyMedium),
            SectionHeader('5 tuần gần đây', icon: Icons.calendar_view_month_rounded),
            Text('Chạm vào một ngày để sửa nếu ghi nhầm.', style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
            const SizedBox(height: Gap.sm),
            Row(children: [for (final d in _dayShort) Expanded(child: Center(child: Text(d, style: context.text.labelSmall)))]),
            const SizedBox(height: Gap.xs),
            for (var w = 0; w < 5; w++)
              Row(children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: _DayCell(
                      habit: h,
                      day: firstWeek.add(Duration(days: w * 7 + i)),
                      value: logs[dayKey(firstWeek.add(Duration(days: w * 7 + i)))] ?? 0,
                      today: today,
                      color: color,
                    ),
                  ),
              ]),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, Habit h) async {
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá thói quen?'),
        content: Text('"${h.name}" và toàn bộ lịch sử sẽ bị xoá. Nếu chỉ muốn nghỉ một thời gian, hãy chọn Tạm dừng.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await context.read<AppState>().deleteHabit(h);
    nav.pop();
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 96),
        padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
        decoration: BoxDecoration(color: context.colors.surfaceContainerLow, borderRadius: BorderRadius.circular(Radii.md)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: context.text.labelMedium?.copyWith(color: context.status.subtle)),
          Text(value, style: context.text.titleMedium),
        ]),
      );
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.habit, required this.day, required this.value, required this.today, required this.color});
  final Habit habit;
  final DateTime day;
  final int value;
  final DateTime today;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final future = day.isAfter(today);
    final done = value >= habit.target;
    final partial = value > 0 && !done;
    final rest = !habit.scheduledOn(day);
    final label = '${_dayLong[day.weekday - 1]} ${day.day}/${day.month}: '
        '${done ? 'đạt' : partial ? 'được ${habitValue(habit, value)}' : rest ? 'ngày nghỉ' : future ? 'chưa tới' : 'chưa làm'}';
    final bg = done ? color : (partial ? color.withValues(alpha: .35) : Colors.transparent);
    final fg = done ? (ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black) : context.colors.onSurface;
    return Semantics(
      label: label,
      button: !future,
      excludeSemantics: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: future ? null : () => _edit(context),
        child: SizedBox(
          height: 48,
          child: Center(
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: day == today ? Border.all(color: context.colors.primary, width: 2) : null,
              ),
              alignment: Alignment.center,
              child: Text('${day.day}',
                  style: context.text.labelMedium?.copyWith(
                      color: future || (rest && !done) ? context.status.subtle : fg,
                      decoration: rest && !done ? TextDecoration.lineThrough : null)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context) async {
    final state = context.read<AppState>();
    final ctrl = TextEditingController(text: value == 0 ? '' : '$value');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_dayLong[day.weekday - 1]} ${day.day}/${day.month}'),
        content: habit.kind == HabitKind.count && habit.target == 1
            ? const Text('Đánh dấu ngày này?')
            : TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                    labelText: habit.kind == HabitKind.count ? 'Số lần' : 'Số phút', helperText: 'Mục tiêu ${habit.target}'),
              ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 0), child: const Text('Xoá ghi nhận')),
          FilledButton(
            onPressed: () => Navigator.pop(
                ctx, habit.kind == HabitKind.count && habit.target == 1 ? 1 : (int.tryParse(ctrl.text.trim()) ?? 0)),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (v != null) await state.setHabitValue(habit, day, v);
  }
}

/// Màn tạo / sửa thói quen.
Future<void> editHabit(BuildContext context, Habit? h) =>
    Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _HabitEditor(habit: h)));

class _HabitEditor extends StatefulWidget {
  const _HabitEditor({this.habit});
  final Habit? habit;
  @override
  State<_HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends State<_HabitEditor> {
  late final _name = TextEditingController(text: widget.habit?.name ?? '');
  late String _icon = widget.habit?.icon ?? 'spa';
  late int _color = widget.habit?.color ?? habitColors.first;
  late HabitKind _kind = widget.habit?.kind ?? HabitKind.count;
  late int _target = widget.habit?.target ?? 1;
  late int _days = widget.habit?.daysMask ?? 0x7F;
  late int? _reminder = widget.habit?.reminderMinute;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Hãy đặt tên thói quen');
      return;
    }
    if (_days == 0) {
      setState(() => _error = 'Chọn ít nhất một ngày trong tuần');
      return;
    }
    setState(() => _saving = true);
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final base = widget.habit ?? Habit(name: name, createdAt: state.now);
      await state.saveHabit(base.copyWith(
        name: name,
        icon: _icon,
        color: _color,
        kind: _kind,
        target: _target,
        daysMask: _days,
        reminderMinute: _reminder,
        clearReminder: _reminder == null,
      ));
      if (_reminder != null && state.permission.notifications != true) await state.requestPermissions();
      nav.pop();
      showMessage(messenger, widget.habit == null ? 'Đã tạo thói quen "$name".' : 'Đã lưu.');
    } catch (e) {
      setState(() {
        _saving = false;
        _error = friendlyError('lưu thói quen', e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = _kind == HabitKind.count ? 'lần' : 'phút';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(tooltip: 'Đóng', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.maybePop(context)),
        title: Text(widget.habit == null ? 'Thói quen mới' : 'Sửa thói quen'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
        children: [
          TextField(
            controller: _name,
            autofocus: widget.habit == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Tên thói quen', hintText: 'Ví dụ: Đọc sách', errorText: _error),
          ),
          const SizedBox(height: Gap.lg),
          Text('Biểu tượng', style: context.text.titleSmall),
          Wrap(children: [
            for (final e in namedIcons.entries.where((e) => e.key != 'task'))
              IconButton(
                tooltip: e.key,
                isSelected: _icon == e.key,
                style: IconButton.styleFrom(
                    backgroundColor: _icon == e.key ? Color(_color).withValues(alpha: .18) : null),
                icon: Icon(e.value, color: _icon == e.key ? Color(_color) : null),
                onPressed: () => setState(() => _icon = e.key),
              ),
          ]),
          const SizedBox(height: Gap.sm),
          Text('Màu', style: context.text.titleSmall),
          Wrap(children: [
            for (final c in habitColors)
              Semantics(
                selected: c == _color,
                button: true,
                label: 'Màu ${habitColors.indexOf(c) + 1}',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => setState(() => _color = c),
                  child: SizedBox.square(
                    dimension: 48,
                    child: Center(
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(c),
                        child: c == _color ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                      ),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: Gap.lg),
          Text('Cách tính', style: context.text.titleSmall),
          const SizedBox(height: Gap.sm),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<HabitKind>(
              segments: const [
                ButtonSegment(value: HabitKind.count, label: Text('Số lần'), icon: Icon(Icons.tag_rounded)),
                ButtonSegment(value: HabitKind.minutes, label: Text('Số phút'), icon: Icon(Icons.timer_rounded)),
              ],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() {
                _kind = v.first;
                _target = _kind == HabitKind.count ? 1 : 15;
              }),
            ),
          ),
          const SizedBox(height: Gap.sm),
          Row(children: [
            Expanded(child: Text('Mục tiêu mỗi ngày: $_target $unit', style: context.text.bodyLarge)),
            IconButton(
                tooltip: 'Giảm mục tiêu',
                onPressed: _target <= 1 ? null : () => setState(() => _target -= _kind == HabitKind.count ? 1 : 5),
                icon: const Icon(Icons.remove_rounded)),
            IconButton(
                tooltip: 'Tăng mục tiêu',
                onPressed: () => setState(() => _target += _kind == HabitKind.count ? 1 : 5),
                icon: const Icon(Icons.add_rounded)),
          ]),
          const SizedBox(height: Gap.md),
          Text('Ngày cần làm', style: context.text.titleSmall),
          const SizedBox(height: Gap.sm),
          Wrap(spacing: Gap.xs, runSpacing: Gap.xs, children: [
            for (var i = 0; i < 7; i++)
              FilterChip(
                label: Text(_dayShort[i]),
                tooltip: _dayLong[i],
                selected: _days & (1 << i) != 0,
                onSelected: (v) => setState(() => _days = v ? _days | (1 << i) : _days & ~(1 << i)),
              ),
          ]),
          const SizedBox(height: Gap.xs),
          Text('Ngày không chọn là ngày nghỉ: không nhắc và không làm đứt chuỗi.',
              style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
          const SizedBox(height: Gap.md),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Nhắc mỗi ngày cần làm'),
            subtitle: Text(_reminder == null
                ? 'Tắt'
                : 'Lúc ${formatTime(DateTime(2000, 1, 1, _reminder! ~/ 60, _reminder! % 60))} · tối đa 1 lần/ngày, bỏ qua nếu đã đạt'),
            value: _reminder != null,
            onChanged: (v) async {
              if (!v) return setState(() => _reminder = null);
              final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 20, minute: 0));
              if (t != null) setState(() => _reminder = t.hour * 60 + t.minute);
            },
          ),
          if (_reminder != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () async {
                  final t = await showTimePicker(
                      context: context, initialTime: TimeOfDay(hour: _reminder! ~/ 60, minute: _reminder! % 60));
                  if (t != null) setState(() => _reminder = t.hour * 60 + t.minute);
                },
                child: const Text('Đổi giờ nhắc'),
              ),
            ),
        ],
      ),
      bottomNavigationBar: Material(
        color: context.colors.surfaceContainer,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.sm),
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(_saving ? 'Đang lưu…' : 'Lưu thói quen'),
            ),
          ),
        ),
      ),
    );
  }
}
