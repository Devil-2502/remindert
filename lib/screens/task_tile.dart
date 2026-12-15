import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/context_triggers.dart';
import '../data/models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'format.dart';
import 'list_widgets.dart';
import 'tag_widgets.dart';
import 'task_actions.dart';
import 'task_editor.dart';

/// Tên ngắn của lịch lặp cho thẻ việc, ví dụ "T2, T4" hoặc "Mỗi 2 tuần".
String shortRepeat(RepeatRule r, DateTime? anchor) {
  final n = r.interval < 1 ? 1 : r.interval;
  switch (r.kind) {
    case Repeat.none:
      return '';
    case Repeat.daily:
      return n == 1 ? 'Hằng ngày' : 'Mỗi $n ngày';
    case Repeat.monthly:
      final w = r.weekdays;
      final what = w == monthlyLastDay ? ' · ngày cuối' : (w > 0 ? ' · ${weekdayShort[w % 8 - 1]} ${nthShort[w ~/ 8]}' : '');
      return (n == 1 ? 'Hằng tháng' : 'Mỗi $n tháng') + what;
    case Repeat.weekly:
      final mask = anchor == null ? r.weekdays : r.maskFor(anchor);
      final days = [for (var d = 1; d <= 7; d++) if (mask & weekdayBit(d) != 0) weekdayShort[d - 1]];
      final what = mask == workdaysMask
          ? 'Ngày làm việc'
          : (days.length == 1 && r.weekdays == 0 ? 'Hằng tuần' : days.join(', '));
      return n == 1 ? what : 'Mỗi $n tuần · $what';
  }
}

/// Một việc. Thứ bậc: tên việc → hạn và trạng thái chính → thông tin phụ.
///
/// * Chỉ một trạng thái chính (xong / quá hạn / hạn), không lặp cảnh báo.
/// * Hạn, giờ nhắc và giờ hoãn có biểu tượng và chữ riêng.
/// * Mọi thao tác (kể cả xoá) có trong nút "Thêm thao tác". Vuốt chỉ là lối
///   tắt: phải = Xong, trái = Hoãn (+1 giờ / tối nay / mai), luôn có Hoàn tác.
class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.task, this.showDate = true, this.showList = true});
  final Task task;
  final bool showDate;
  final bool showList; // Ẩn khi đang xem trong chính danh sách đó.

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final colors = context.colors;
    final status = context.status;
    final subs = state.subtasksOf(task);
    final doneSubs = subs.where((s) => s.done).length;
    final now = state.now;
    final busy = state.isBusy(task.id);
    final overdue = task.overdueAt(now);
    final snooze = task.activeSnooze(now);
    final actions = TaskActions(context);
    final waiting = task.done ? const <Task>[] : state.waitingOn(task);

    // Trạng thái chính: chỉ một dòng.
    final Widget? primary;
    if (task.done) {
      primary = MetaItem(
        icon: task.skipped ? Icons.skip_next_rounded : Icons.check_circle_rounded,
        text: task.skipped
            ? 'Đã bỏ qua lần này'
            : 'Xong${task.completedAt == null ? '' : ' ${formatDue(task.completedAt, now: now).toLowerCase()}'}',
        color: status.done,
      );
    } else if (overdue) {
      primary = MetaItem(
        icon: Icons.error_rounded,
        text: '${formatOverdue(task.dueAt!, now: now)} · hạn ${formatDue(task.dueAt, now: now).toLowerCase()}',
        color: colors.error,
        strong: true,
      );
    } else if (task.isBlock) {
      final start = task.startAt!;
      primary = TimeChip(
        icon: Icons.schedule_rounded,
        text: '${showDate ? formatDue(start, now: now) : formatTime(start)}–${formatTime(task.dueAt!)}',
      );
    } else if (task.dueAt != null) {
      primary = TimeChip(
        icon: Icons.event_rounded,
        text: showDate ? formatDue(task.dueAt, now: now) : formatTime(task.dueAt!),
        semanticsPrefix: 'Hạn ',
      );
    } else {
      primary = null;
    }

    final doneBy = task.done ? state.sharedDoneBy[task.id] : null;
    final secondary = <Widget>[
      if (doneBy != null && doneBy.isNotEmpty)
        MetaItem(icon: Icons.person_rounded, text: 'Xong bởi $doneBy', color: status.subtle),
      if (waiting.isNotEmpty)
        MetaItem(
          icon: Icons.hourglass_top_rounded,
          text: 'Chờ: ${waiting.first.title}${waiting.length > 1 ? ' +${waiting.length - 1}' : ''}',
          color: status.subtle,
          strong: true,
        ),
      if (task.alarm && !task.done && task.remindAt != null && state.alarmsEnabled)
        const SmallIcon(Icons.alarm_rounded, label: 'Báo thức'),
      if (task.description.trim().isNotEmpty) const SmallIcon(Icons.notes_rounded, label: 'Có ghi chú'),
      if (state.attachmentsOf(task.id).isNotEmpty) const SmallIcon(Icons.attach_file_rounded, label: 'Có tệp đính kèm'),
      if (state.contextOf(task.done ? null : task.id) case final c?)
        SmallIcon(c.kind == ContextKind.charge ? Icons.battery_charging_full_rounded : Icons.bluetooth_rounded, label: c.label),
      if (!task.done && snooze != null)
        MetaItem(icon: Icons.snooze_rounded, text: 'Hoãn nhắc đến ${formatTime(snooze)}', color: status.snoozed)
      else if (!task.done && !overdue && task.remindBefore > 0 && task.remindAt != null)
        MetaItem(
            icon: Icons.notifications_none_rounded,
            text: 'Nhắc ${formatTime(task.remindAt!)}${task.extraReminders.isEmpty ? '' : ' +${task.extraReminders.length}'}'),
      if (task.rule.repeats && task.dueAt != null) MetaItem(icon: Icons.repeat_rounded, text: shortRepeat(task.rule, task.anchor)),
      if (!task.done && task.missedCount > 0) MetaItem(icon: Icons.history_rounded, text: 'Đã lỡ ${task.missedCount} lần'),
      if (subs.isNotEmpty) MetaItem(icon: Icons.checklist_rounded, text: '$doneSubs/${subs.length}'),
      if (task.priority == Priority.high && !task.done) PriorityDot(color: status.high),
      if (task.tag.isNotEmpty) TagLabel(task.tag),
      if (state.listById(task.listId) case final l? when showList) ListLabel(l),
    ];

    return ValueListenableBuilder<Set<int>?>(
      valueListenable: state.selection,
      builder: (context, selected, _) {
        final selecting = selected != null;
        final isSelected = selected?.contains(task.id) ?? false;

        Widget leading;
        if (selecting) {
          leading = Checkbox(
            value: isSelected,
            semanticLabel: 'Chọn việc ${task.title}',
            onChanged: (_) => _toggleSelect(state),
          );
        } else if (busy) {
          leading = const SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, semanticsLabel: 'Đang xử lý')),
            ),
          );
        } else {
          leading = IconButton(
            tooltip: task.done ? 'Chuyển về chưa xong' : 'Đánh dấu xong',
            onPressed: () => actions.toggleDone(task),
            icon: RoundCheck(
              done: task.done,
              color: task.done ? context.brand.mint : (overdue ? colors.error : colors.outline),
            ),
          );
        }

        final listColor = state.listById(task.listId)?.color;
        final dark = context.isDark;
        final card = Material(
          color: isSelected ? colors.primaryContainer : (dark ? colors.surfaceContainerLow : colors.surfaceContainerLowest),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg),
            side: BorderSide(
              color: isSelected
                  ? colors.primary.withValues(alpha: .55)
                  : colors.outlineVariant.withValues(alpha: dark ? .45 : .55),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: selecting ? () => _toggleSelect(state) : () => openTaskEditor(context, task),
            onLongPress: () => _toggleSelect(state),
            child: Padding(
              padding: EdgeInsets.fromLTRB(Gap.xs, context.density.tilePad, 0, context.density.tilePad),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                leading,
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(top: context.density.compact ? Gap.sm : Gap.md, bottom: Gap.xs, left: Gap.xs),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        task.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(
                          decoration: task.done ? TextDecoration.lineThrough : null,
                          color: task.done ? status.subtle : colors.onSurface,
                        ),
                      ),
                      if (primary != null) ...[const SizedBox(height: Gap.xs), primary],
                      if (secondary.isNotEmpty) ...[
                        const SizedBox(height: Gap.xs),
                        Wrap(
                          spacing: Gap.md,
                          runSpacing: Gap.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: secondary,
                        ),
                      ],
                    ]),
                  ),
                ),
                if (!selecting)
                  IconButton(
                    tooltip: 'Thêm thao tác cho "${task.title}"',
                    icon: Icon(Icons.more_vert_rounded, color: colors.onSurfaceVariant),
                    onPressed: busy ? null : () => actions.showMenu(task),
                  )
                else
                  const SizedBox(width: Gap.md),
              ]),
            ),
          ),
        );
        // Dải màu mỏng của danh sách bên trái + bóng rất nhẹ (chỉ nền sáng).
        final tile0 = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.lg),
            boxShadow: dark || task.done
                ? null
                : [BoxShadow(color: colors.shadow.withValues(alpha: .06), blurRadius: 10, offset: const Offset(0, 3))],
          ),
          child: Stack(children: [
            card,
            if (listColor != null)
              Positioned(
                left: 6,
                top: 14,
                bottom: 14,
                child: ExcludeSemantics(
                  child: Container(
                    width: 3.5,
                    decoration: BoxDecoration(
                      color: Color(listColor),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
          ]),
        );

        // Đang chờ việc khác: mờ đi nhưng vẫn chạm, sửa, đánh dấu xong được.
        final tile = waiting.isEmpty && !task.done ? tile0 : Opacity(opacity: task.done ? .72 : .62, child: tile0);
        return Padding(
          padding: EdgeInsets.symmetric(vertical: context.density.tileGap),
          child: selecting
              ? tile
              : Dismissible(
                  key: ValueKey('task-${task.id}'),
                  // 5.1: phải = Xong (hoặc mở lại), trái = Hoãn. Thẻ không bị gỡ
                  // khỏi danh sách: thao tác chạy rồi thẻ tự về đúng nhóm; luôn có Hoàn tác.
                  direction: busy ? DismissDirection.none : DismissDirection.horizontal,
                  dismissThresholds: const {DismissDirection.startToEnd: .32, DismissDirection.endToStart: .32},
                  onUpdate: (d) {
                    if (d.reached != d.previousReached && d.reached && state.haptics) HapticFeedback.selectionClick();
                  },
                  background: _SwipeBg(
                    left: true,
                    color: context.brand.mint,
                    icon: task.done ? Icons.undo_rounded : Icons.check_rounded,
                    label: task.done ? 'Chưa xong' : 'Xong',
                  ),
                  secondaryBackground: _SwipeBg(
                    left: false,
                    color: context.brand.accent,
                    icon: Icons.schedule_send_rounded,
                    label: 'Hoãn',
                  ),
                  confirmDismiss: (dir) async {
                    if (dir == DismissDirection.startToEnd) {
                      await actions.toggleDone(task);
                    } else {
                      await actions.swipePostpone(task);
                    }
                    return false;
                  },
                  child: tile,
                ),
        );
      },
    );
  }

  void _toggleSelect(AppState state) {
    final id = task.id;
    if (id == null) return;
    final current = state.selection.value;
    final next = {...?current};
    if (!next.remove(id)) next.add(id);
    state.selection.value = next.isEmpty && current != null ? null : next;
  }
}

/// Giờ của việc dạng chip nhỏ (màu chủ đạo nhạt).
class TimeChip extends StatelessWidget {
  const TimeChip({super.key, required this.icon, required this.text, this.semanticsPrefix = ''});
  final IconData icon;
  final String text;
  final String semanticsPrefix;

  @override
  Widget build(BuildContext context) {
    final c = context.colors.primary;
    return Semantics(
      label: '$semanticsPrefix$text',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: context.colors.primaryContainer.withValues(alpha: context.isDark ? .5 : .7),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: c),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.labelMedium?.copyWith(color: c, fontWeight: FontWeight.w700)),
          ),
        ]),
      ),
    );
  }
}

/// Biểu tượng nhỏ không chữ (báo thức, ghi chú); trình đọc màn hình đọc nhãn.
class SmallIcon extends StatelessWidget {
  const SmallIcon(this.icon, {super.key, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        child: Icon(icon, size: 16, color: context.status.subtle, semanticLabel: label),
      );
}

/// Chấm màu + chữ cho mức ưu tiên (không chỉ dựa vào màu).
class PriorityDot extends StatelessWidget {
  const PriorityDot({super.key, required this.color, this.text = 'Ưu tiên cao'});
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
        ),
      ]);
}

/// Ô tròn lớn để đánh dấu xong: viền khi chưa xong, nền bạc hà + dấu tích nảy đàn hồi khi xong.
class RoundCheck extends StatelessWidget {
  const RoundCheck({super.key, required this.done, required this.color, this.size = 28});
  final bool done;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        key: ValueKey(done),
        tween: Tween(begin: done ? 0.72 : 1.0, end: 1.0),
        duration: context.motion(const Duration(milliseconds: 340)),
        curve: Curves.elasticOut,
        builder: (_, s, child) => Transform.scale(scale: s, child: child),
        child: AnimatedContainer(
          duration: context.motion(const Duration(milliseconds: 220)),
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? color : Colors.transparent,
            border: Border.all(color: color, width: 2.2),
            boxShadow: done
                ? [BoxShadow(color: color.withValues(alpha: .32), blurRadius: 8, offset: const Offset(0, 2))]
                : null,
          ),
          child: AnimatedSwitcher(
            duration: context.motion(const Duration(milliseconds: 200)),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: done
                ? Icon(Icons.check_rounded, key: const ValueKey(1), size: size * .68,
                    color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black87)
                : const SizedBox.shrink(key: ValueKey(0)),
          ),
        ),
      );
}

/// Nền hiện ra khi vuốt thẻ việc.
class _SwipeBg extends StatelessWidget {
  const _SwipeBg({required this.left, required this.color, required this.icon, required this.label});
  final bool left;
  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final fg = ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black87;
    final children = [
      Icon(icon, color: fg),
      const SizedBox(width: Gap.sm),
      Text(label, style: context.text.labelLarge?.copyWith(color: fg, fontWeight: FontWeight.w700)),
    ];
    return Container(
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: Gap.xl),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(Radii.lg)),
      child: Row(mainAxisSize: MainAxisSize.min, children: left ? children : children.reversed.toList()),
    );
  }
}
