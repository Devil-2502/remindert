import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../ui/theme.dart' show AppThemeX;

import '../app_state.dart';
import '../data/auto_schedule.dart';
import '../data/companion_models.dart';
import 'companion_corner.dart' show rewardNote;
import '../data/models.dart';
import '../ui/celebrate.dart';
import '../ui/companion.dart';
import 'feedback.dart';
import 'focus_screen.dart' show openFocus;
import 'format.dart';
import 'list_widgets.dart';
import 'pickers.dart';
import 'task_editor.dart';

/// Các thao tác trên một việc, kèm phản hồi đúng với kết quả thực tế.
/// Dùng chung cho thẻ việc, khu "Tiếp theo" và nhóm quá hạn.
class TaskActions {
  TaskActions(this.context);
  final BuildContext context;

  AppState get _state => context.read<AppState>();
  ScaffoldMessengerState get _messenger => ScaffoldMessenger.of(context);

  Future<void> toggleDone(Task t) => t.done ? reopen(t) : complete(t);

  Future<void> complete(Task t, {bool skip = false}) async {
    final state = _state;
    final messenger = _messenger;
    try {
      final before = state.todayProgress.left;
      if (state.haptics && !skip) HapticFeedback.lightImpact();
      final o = await state.complete(t, skip: skip);
      if (o == null) return; // Đang xử lý lần bấm trước.
      final msg = describeCompletion(o, state.permission, skip: skip);
      final p = state.todayProgress;
      // Vừa xong việc cuối cùng của hôm nay: lời mừng ngắn của Bạn Mầm.
      final allDone = !skip && !msg.error && before > 0 && p.total > 0 && p.left == 0;
      final cheer = allDone && state.showCompanion;
      if (!skip && !msg.error) state.react(allDone: allDone);
      if (allDone && context.mounted) {
        if (state.haptics) HapticFeedback.mediumImpact();
        showLeafConfetti(context);
      } else if (!skip && !msg.error && o.result.reward.newStage != null && context.mounted) {
        if (state.haptics) HapticFeedback.mediumImpact();
        showLeafConfetti(context);
      }
      if (!skip && !msg.error && o.result.reward.seeds > 0 && state.cornerVisible && context.mounted) {
        showSeedPop(context, seeds: o.result.reward.seeds);
      }
      final note = skip || msg.error ? null : rewardNote(state, o.result.reward, RewardSource.task);
      final text = cheer ? '${msg.text} ${MamSays.allDone(p.done)}' : msg.text;
      showMessage(
        messenger,
        note == null ? text : '$text $note',
        error: msg.error,
        action: o.result.alreadyDone || skip
            ? null
            : SnackBarAction(label: 'Hoàn tác', onPressed: () => state.reopen(t)),
      );
    } catch (e) {
      showMessage(messenger, friendlyError('cập nhật việc', e), error: true);
    }
  }

  Future<void> reopen(Task t) async {
    final state = _state;
    final messenger = _messenger;
    try {
      final r = await state.reopen(t);
      if (r == null) return;
      final msg = describeSchedule(r, state.permission, prefix: 'Đã chuyển về chưa xong.');
      showMessage(messenger, msg.text, error: msg.error);
    } catch (e) {
      showMessage(messenger, friendlyError('cập nhật việc', e), error: true);
    }
  }

  Future<void> postpone(Task t) async {
    final picked = await showPostponeSheet(context);
    if (picked == null) return;
    await postponeTo(t, picked);
  }

  /// Vuốt trái trên thẻ việc: hoãn nhanh (+1 giờ / tối nay / mai).
  Future<void> swipePostpone(Task t) async {
    final picked = await showSwipePostponeSheet(context, now: _state.now);
    if (picked == null) return;
    await postponeTo(t, picked);
  }

  /// Dời hạn sang [picked], luôn có Hoàn tác. Khung giờ giữ thời lượng.
  Future<void> postponeTo(Task t, DateTime picked) async {
    final state = _state;
    final messenger = _messenger;
    if (t.isBlock) return moveStart(t, picked);
    final oldDue = t.dueAt;
    try {
      final r = await state.postpone(t, picked);
      if (r == null) return;
      final msg = describeSchedule(r, state.permission, prefix: 'Đã dời "${t.title}" sang ${formatDue(picked).toLowerCase()}.');
      showMessage(
        messenger,
        msg.text,
        error: msg.error,
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () async {
            final now = state.taskById(t.id!);
            if (now == null) return;
            try {
              if (oldDue == null) {
                await state.saveTask(now.copyWith(clearDue: true));
              } else {
                await state.postpone(now, oldDue);
              }
            } catch (e) {
              showMessage(messenger, friendlyError('hoàn tác', e), error: true);
            }
          },
        ),
      );
    } catch (e) {
      showMessage(messenger, friendlyError('dời lịch', e), error: true);
    }
  }

  /// Dời khung giờ sang giờ bắt đầu mới (kéo thả trên Lịch hoặc nút Dời).
  /// Báo nếu trùng giờ với việc khác; có nút Hoàn tác.
  Future<void> moveStart(Task t, DateTime start) async {
    final state = _state;
    final messenger = _messenger;
    final oldDue = t.dueAt;
    final due = start.add(Duration(minutes: t.durationMin));
    if (oldDue == due) return;
    try {
      final r = await state.postpone(t, due);
      if (r == null) return;
      final moved = state.taskById(t.id!) ?? t.copyWith(dueAt: due);
      final clash = state.overlapsWith(moved);
      var text = 'Đã dời "${t.title}" sang ${formatDue(start)}–${formatTime(due)}.';
      if (clash.isNotEmpty) text += ' Lưu ý: trùng giờ với "${clash.first.title}".';
      final msg = describeSchedule(r, state.permission, prefix: text);
      showMessage(messenger, msg.text,
          error: msg.error,
          action: oldDue == null
              ? null
              : SnackBarAction(label: 'Hoàn tác', onPressed: () => state.postpone(state.taskById(t.id!) ?? t, oldDue)));
    } catch (e) {
      showMessage(messenger, friendlyError('dời lịch', e), error: true);
    }
  }

  /// Xếp một việc chưa có lịch vào giờ [start] (kéo từ khay "Chưa xếp lịch"
  /// hoặc nút Xếp lịch). Thời lượng mặc định 30 phút. Có Hoàn tác.
  Future<void> scheduleAt(Task t, DateTime start, {int? minutes}) async {
    final state = _state;
    final messenger = _messenger;
    final fresh = state.taskById(t.id!) ?? t;
    final dur = minutes ?? (fresh.durationMin > 0 ? fresh.durationMin : 30);
    try {
      final (saved, r) = await state.saveTask(fresh.copyWith(dueAt: start.add(Duration(minutes: dur)), durationMin: dur));
      final clash = state.overlapsWith(saved);
      var text = 'Đã xếp "${t.title}" lúc ${formatDue(start)}–${formatTime(saved.dueAt!)}.';
      if (clash.isNotEmpty) text += ' Lưu ý: trùng giờ với "${clash.first.title}".';
      final msg = describeSchedule(r, state.permission, prefix: text);
      showMessage(messenger, msg.text,
          error: msg.error,
          action: SnackBarAction(
            label: 'Hoàn tác',
            onPressed: () async {
              final now = state.taskById(t.id!);
              if (now == null) return;
              try {
                await state.saveTask(now.copyWith(
                    dueAt: fresh.dueAt, clearDue: fresh.dueAt == null, durationMin: fresh.durationMin));
              } catch (e) {
                showMessage(messenger, friendlyError('hoàn tác', e), error: true);
              }
            },
          ));
    } catch (e) {
      showMessage(messenger, friendlyError('xếp lịch', e), error: true);
    }
  }

  /// Đổi thời lượng của khung giờ (kéo mép dưới của khối hoặc nút). Giờ bắt
  /// đầu giữ nguyên. Có Hoàn tác.
  Future<void> setDuration(Task t, int minutes) async {
    final state = _state;
    final messenger = _messenger;
    final fresh = state.taskById(t.id!) ?? t;
    final start = fresh.startAt ?? fresh.dueAt;
    if (start == null || minutes == fresh.durationMin || minutes < 5) return;
    try {
      final (saved, r) = await state.saveTask(fresh.copyWith(dueAt: start.add(Duration(minutes: minutes)), durationMin: minutes));
      final msg = describeSchedule(r, state.permission,
          prefix: 'Đã đổi "${t.title}" thành ${formatTime(start)}–${formatTime(saved.dueAt!)}.');
      showMessage(messenger, msg.text,
          error: msg.error,
          action: SnackBarAction(
            label: 'Hoàn tác',
            onPressed: () async {
              final now = state.taskById(t.id!);
              if (now == null) return;
              try {
                await state.saveTask(now.copyWith(dueAt: fresh.dueAt, durationMin: fresh.durationMin));
              } catch (e) {
                showMessage(messenger, friendlyError('hoàn tác', e), error: true);
              }
            },
          ));
    } catch (e) {
      showMessage(messenger, friendlyError('đổi thời lượng', e), error: true);
    }
  }

  /// Nút thay cho kéo thả: chọn giờ bắt đầu và thời lượng.
  Future<void> pickSlot(Task t, DateTime day) async {
    final base = t.startAt ?? DateTime(day.year, day.month, day.day, 9);
    final time = await showTimePicker(context: context, initialTime: TimeOfDay(hour: base.hour, minute: base.minute), helpText: 'Bắt đầu lúc');
    if (time == null || !context.mounted) return;
    final dur = await showModalBottomSheet<int>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('Thời lượng')),
          for (final m in const [15, 30, 45, 60, 90, 120])
            ListTile(
              title: Text(formatDuration(m)),
              trailing: m == (t.durationMin > 0 ? t.durationMin : 30) ? const Icon(Icons.check_rounded) : null,
              onTap: () => Navigator.pop(ctx, m),
            ),
        ]),
      ),
    );
    if (dur == null) return;
    await scheduleAt(t, DateTime(day.year, day.month, day.day, time.hour, time.minute), minutes: dur);
  }

  /// Áp dụng các gợi ý xếp lịch đã chọn; một nút Hoàn tác trả tất cả về
  /// "Chưa xếp lịch" với thời lượng cũ.
  Future<int> applySuggestions(List<SlotSuggestion> picks) async {
    final state = _state;
    final messenger = _messenger;
    final before = <int, Task>{};
    var failed = 0;
    for (final p in picks) {
      final fresh = state.taskById(p.task.id!);
      if (fresh == null || fresh.done || fresh.dueAt != null) continue; // Đã đổi ở nơi khác.
      try {
        await state.saveTask(fresh.copyWith(dueAt: p.end, durationMin: p.minutes));
        before[fresh.id!] = fresh;
      } catch (_) {
        failed++;
      }
    }
    final n = before.length;
    showMessage(
      messenger,
      n == 0
          ? 'Chưa xếp được việc nào. Thử kéo việc vào giờ trống.'
          : 'Đã xếp $n việc vào lịch.${failed > 0 ? ' $failed việc không lưu được.' : ''}',
      error: n == 0 || failed > 0,
      action: n == 0
          ? null
          : SnackBarAction(
              label: 'Hoàn tác',
              onPressed: () async {
                for (final old in before.values) {
                  final now = state.taskById(old.id!);
                  if (now == null) continue;
                  try {
                    await state.saveTask(now.copyWith(clearDue: true, durationMin: old.durationMin));
                  } catch (e) {
                    showMessage(messenger, friendlyError('hoàn tác', e), error: true);
                  }
                }
              },
            ),
    );
    return n;
  }

  Future<void> snooze(Task t) async {
    final state = _state;
    final messenger = _messenger;
    final until = await showSnoozeSheet(context);
    if (until == null) return;
    try {
      final r = await state.snooze(t, until);
      if (r == null) return;
      final msg = describeSchedule(r, state.permission, prefix: 'Đã hoãn nhắc.');
      showMessage(messenger, msg.text, error: msg.error);
    } catch (e) {
      showMessage(messenger, friendlyError('hoãn nhắc', e), error: true);
    }
  }

  Future<void> duplicate(Task t) async {
    final state = _state;
    final messenger = _messenger;
    try {
      final res = await state.duplicate(t);
      if (res == null) return;
      final (copy, r) = res;
      final msg = describeSchedule(r, state.permission, prefix: 'Đã tạo bản sao.');
      showMessage(
        messenger,
        msg.text,
        error: msg.error,
        action: SnackBarAction(
          label: 'Mở',
          onPressed: () {
            final fresh = state.taskById(copy.id!);
            if (fresh != null && context.mounted) openTaskEditor(context, fresh);
          },
        ),
      );
    } catch (e) {
      showMessage(messenger, friendlyError('nhân bản việc', e), error: true);
    }
  }

  /// Có việc khác đang chờ [t]: hỏi trước khi xoá. Trả về true nếu được xoá.
  Future<bool> confirmDependents(Task t) async {
    final waiting = _state.dependentsOf(t);
    if (waiting.isEmpty) return true;
    final names = waiting.map((x) => '"${x.title}"').take(3).join(', ');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Có việc đang chờ việc này'),
        content: Text('$names đang chờ "${t.title}". Xoá việc này thì các việc đó không chờ nữa và sẽ được nhắc như bình thường. '
            'Nếu khôi phục từ thùng rác, chúng sẽ chờ lại.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá và bỏ chờ')),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> delete(Task t, {bool confirmed = false}) async {
    final state = _state;
    final messenger = _messenger;
    if (!confirmed && !await confirmDependents(t)) return;
    try {
      await state.deleteTask(t);
      showMessage(
        messenger,
        'Đã chuyển "${t.title}" vào thùng rác (giữ 30 ngày).',
        action: SnackBarAction(
          label: 'Hoàn tác',
          onPressed: () async {
            try {
              await state.restoreTask(t);
            } catch (e) {
              showMessage(messenger, friendlyError('khôi phục việc', e), error: true);
            }
          },
        ),
      );
    } catch (e) {
      showMessage(messenger, friendlyError('xoá việc', e), error: true);
    }
  }

  /// Menu thao tác đầy đủ (thay cho cử chỉ vuốt).
  Future<void> showMenu(Task t) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(t.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(ctx).textTheme.titleMedium),
          ),
          _item(ctx, 'done', t.done ? Icons.undo_rounded : Icons.check_circle_outline_rounded,
              t.done ? 'Chuyển về chưa xong' : 'Đánh dấu xong'),
          if (!t.done) _item(ctx, 'postpone', Icons.event_repeat_rounded, 'Dời lịch…'),
          if (!t.done && t.dueAt != null) _item(ctx, 'snooze', Icons.snooze_rounded, 'Hoãn nhắc…'),
          if (!t.done && t.repeats) _item(ctx, 'skip', Icons.skip_next_rounded, 'Bỏ qua lần này'),
          _item(ctx, 'edit', Icons.edit_rounded, 'Sửa'),
          if (!t.done && _state.showFocus) _item(ctx, 'focus', Icons.timer_rounded, 'Bắt đầu tập trung'),
          _item(ctx, 'duplicate', Icons.copy_all_rounded, 'Nhân bản'),
          _item(ctx, 'list', Icons.drive_file_move_rounded, 'Chuyển danh sách…'),
          if (!t.done) _item(ctx, 'week', Icons.star_outline_rounded, t.weekKey == null ? 'Đánh dấu quan trọng tuần này' : 'Bỏ khỏi việc quan trọng tuần'),
          _item(ctx, 'delete', Icons.delete_outline_rounded, 'Chuyển vào thùng rác', danger: true),
        ]),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'done':
        await toggleDone(t);
      case 'postpone':
        await postpone(t);
      case 'snooze':
        await snooze(t);
      case 'skip':
        await complete(t, skip: true);
      case 'edit':
        await openTaskEditor(context, t);
      case 'duplicate':
        await duplicate(t);
      case 'focus':
        await openFocus(context, taskId: t.id);
      case 'list':
        final picked = await pickList(context, t.listId);
        if (picked != null) await _state.moveToList(t, picked == 0 ? null : picked);
      case 'week':
        await _state.setWeekImportant(t, t.weekKey == null);
      case 'delete':
        await delete(t);
    }
  }

  Widget _item(BuildContext ctx, String value, IconData icon, String label, {bool danger = false}) {
    final color = danger ? Theme.of(ctx).colorScheme.error : null;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(label, style: TextStyle(color: color)),
      onTap: () => Navigator.pop(ctx, value),
    );
  }
}
