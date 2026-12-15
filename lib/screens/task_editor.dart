import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../ui/icons.dart';
import 'list_widgets.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/vi_text.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'ai_breakdown.dart';
import 'feedback.dart';
import 'task_attachments.dart';
import 'context_picker.dart';
import '../data/context_triggers.dart';
import 'format.dart';
import 'pickers.dart';
import 'repeat_editor.dart';
import 'tag_widgets.dart';
import '../data/planner_models.dart';
import 'focus_screen.dart' show openFocus;
import 'note_editor.dart' show openNoteEditor;
import 'task_tile.dart' show shortRepeat;
import 'templates.dart';

export 'pickers.dart' show quickTimes;

/// Mở màn hình thêm/sửa việc. [task] = null để tạo việc mới.
///
/// [prefill] và [checklist] điền sẵn cho việc mới (từ thêm nhanh hoặc mẫu).
Future<void> openTaskEditor(BuildContext context, Task? task, {Task? prefill, List<String> checklist = const []}) {
  return Navigator.of(context).push(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => TaskEditor(task: task, prefill: prefill, checklist: checklist),
  ));
}

/// Các lựa chọn thời lượng (phút). 0 = chỉ là hạn chót.
const durationOptions = [0, 15, 30, 45, 60, 90, 120, 180, 240];

String durationLabel(int m) => m == 0 ? 'Chỉ là hạn chót' : formatDuration(m);

/// Phạm vi khi sửa lịch của một việc lặp lại.
enum EditScope { thisOnly, thisAndFuture }

/// Tính bản việc sẽ lưu từ bản cũ [old] và các giá trị trên màn hình.
///
/// * Chỉ đổi số phút nhắc trước / tên / chi tiết: giữ nguyên mốc gốc và lần lặp
///   (31/01 → 28/02 → 31/03 vẫn đúng).
/// * Đổi hạn, phạm vi "chỉ lần này": chỉ dời hạn của lần này; lịch giữ nguyên.
/// * Đổi hạn hoặc quy tắc, phạm vi "lần này và các lần sau": lịch tính lại từ
///   hạn mới (nếu giới hạn số lần thì giữ số lần còn lại).
Task buildEditedTask({
  required Task? old,
  required DateTime now,
  required String title,
  required String description,
  required DateTime? due,
  required RepeatRule rule,
  required int remindBefore,
  required Priority priority,
  required String tag,
  required bool keepSnooze,
  EditScope scope = EditScope.thisAndFuture,
  int? durationMin,
  int? listId,
  List<int> extraReminders = const [],
}) {
  final effRule = due == null ? RepeatRule.none : rule;
  final base = old ?? Task(title: title, createdAt: now);
  var t = base.copyWith(
    title: title,
    description: description,
    priority: priority,
    tag: tag,
    remindBefore: due == null ? 0 : remindBefore,
    clearSnooze: !keepSnooze,
    durationMin: due == null ? 0 : durationMin,
    listId: listId,
    clearList: listId == null,
    extraReminders: due == null ? const [] : normalizeReminders(extraReminders, primary: remindBefore),
  );
  if (due == null) {
    return t.copyWith(clearDue: true, rule: RepeatRule.none, clearAnchor: true, clearOccurrenceAt: true, occurrenceIndex: 0);
  }
  final dueChanged = old?.dueAt != due;
  final ruleChanged = (old?.rule ?? RepeatRule.none) != effRule;
  if (old != null && !dueChanged && !ruleChanged) return t; // Lịch không đổi.
  if (old != null && old.repeats && effRule.repeats && !ruleChanged && scope == EditScope.thisOnly) {
    return t.copyWith(dueAt: due, occurrenceAt: old.slotAt);
  }
  var newRule = effRule;
  if (old != null && old.repeats && !ruleChanged && effRule.count != null) {
    final left = effRule.count! - old.occurrenceIndex;
    newRule = effRule.copyWith(count: left < 1 ? 1 : left);
  }
  return t.copyWith(
    dueAt: due,
    rule: newRule,
    repeatAnchor: newRule.repeats ? due : null,
    clearAnchor: !newRule.repeats,
    occurrenceAt: due,
    occurrenceIndex: 0,
    missedCount: 0,
  );
}

/// Câu tóm tắt lịch, ví dụ "Nhắc lúc 08:45, trước hạn 15 phút; lặp vào thứ Hai và thứ Tư".
String scheduleSummary({
  required DateTime? due,
  required int remindBefore,
  required RepeatRule rule,
  DateTime? anchor,
  DateTime? snooze,
  required DateTime now,
  int durationMin = 0,
}) {
  if (due == null) return 'Chưa đặt hạn nên sẽ không có lời nhắc.';
  final start = due.subtract(Duration(minutes: durationMin));
  final remindAt = start.subtract(Duration(minutes: remindBefore));
  final parts = <String>[];
  if (snooze != null) {
    parts.add('Đang hoãn nhắc đến ${formatDue(snooze, now: now).toLowerCase()}');
  } else if (!remindAt.isAfter(now)) {
    parts.add('Giờ nhắc ${formatDue(remindAt, now: now).toLowerCase()} đã qua');
  } else {
    final when = isSameDay(remindAt, due) ? formatTime(remindAt) : formatDue(remindAt, now: now).toLowerCase();
    final what = durationMin > 0 ? 'giờ bắt đầu' : 'hạn';
    parts.add(remindBefore == 0
        ? 'Nhắc lúc $when, đúng $what'
        : 'Nhắc lúc $when, trước $what ${formatMinutes(remindBefore)}');
  }
  if (rule.repeats) parts.add(rule.describe(anchor ?? due));
  return parts.join('; ');
}

class TaskEditor extends StatefulWidget {
  const TaskEditor({super.key, this.task, this.prefill, this.checklist = const []});
  final Task? prefill;
  final List<String> checklist;
  final Task? task;

  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  late final _title = TextEditingController(text: _src?.title ?? '');
  late final _desc = TextEditingController(text: _src?.description ?? '');
  final _newSub = TextEditingController();
  final _titleFocus = FocusNode();
  final _subFocus = FocusNode();
  late DateTime? _due = _src?.dueAt;
  late Priority _priority = _src?.priority ?? Priority.medium;
  late RepeatRule _rule = _src?.rule ?? RepeatRule.none;
  late int _remindBefore = _src?.remindBefore ?? 0;
  late String _tag = _src?.tag ?? '';
  late List<Subtask> _subs = widget.task?.id == null
      ? [for (final c in widget.checklist) Subtask(title: c)]
      : List.of(context.read<AppState>().subtasksOf(widget.task!));
  late int _duration = _src?.durationMin ?? 0;
  late int? _listId = _src?.listId;
  late List<int> _extra = [...?_src?.extraReminders];
  late bool _alarm = _src?.alarm ?? false;
  late bool _depRemind = _src?.remindWhileWaiting ?? false;
  late Set<int> _deps = {...?context.read<AppState>().deps[widget.task?.id]};
  late final Set<int> _deps0 = {..._deps};
  List<AttachmentDraft> _drafts = [];
  late ContextTrigger? _ctx = context.read<AppState>().contextOf(widget.task?.id);
  late final ContextTrigger? _ctx0 = _ctx;
  bool get _ctxChanged => _ctx == null ? _ctx0 != null : !_ctx!.sameAs(_ctx0);

  /// Nguồn giá trị ban đầu: việc đang sửa, hoặc bản điền sẵn cho việc mới.
  Task? get _src => widget.task ?? widget.prefill;
  late DateTime? _snooze = widget.task?.activeSnooze(DateTime.now());
  late bool _details = _hasDetails;
  bool _saving = false;
  bool _closing = false;
  String? _titleError;
  String? _saveError;

  bool get _isNew => widget.task?.id == null;

  bool get _hasDetails {
    final t = _src;
    if (t == null) return false;
    return t.description.isNotEmpty ||
        t.priority != Priority.medium ||
        t.tag.isNotEmpty ||
        widget.checklist.isNotEmpty ||
        (t.id != null && context.read<AppState>().attachmentsOf(t.id).isNotEmpty) ||
        (t.id != null && context.read<AppState>().subtasksOf(t).isNotEmpty);
  }

  /// Có thay đổi chưa lưu.
  bool get _dirty {
    final t = widget.task;
    final subsChanged = t?.id == null
        ? _subs.isNotEmpty
        : !_sameSubs(context.read<AppState>().subtasksOf(t!), _subs);
    return _drafts.isNotEmpty ||
        _ctxChanged ||
        _title.text.trim() != (t?.title ?? '') ||
        _desc.text.trim() != (t?.description ?? '') ||
        _due != t?.dueAt ||
        _priority != (t?.priority ?? Priority.medium) ||
        (_due == null ? false : _rule != (t?.rule ?? RepeatRule.none)) ||
        _remindBefore != (t?.remindBefore ?? 0) ||
        _duration != (t?.durationMin ?? 0) ||
        _tag != (t?.tag ?? '') ||
        _listId != t?.listId ||
        _extra.join(',') != (t?.extraReminders ?? const []).join(',') ||
        _snooze != t?.activeSnooze(DateTime.now()) ||
        _newSub.text.trim().isNotEmpty ||
        _alarm != (t?.alarm ?? false) ||
        _depRemind != (t?.remindWhileWaiting ?? false) ||
        _deps.length != _deps0.length ||
        !_deps.containsAll(_deps0) ||
        subsChanged;
  }

  bool _sameSubs(List<Subtask> a, List<Subtask> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].title != b[i].title || a[i].done != b[i].done) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _desc, _newSub]) {
      c.addListener(_onEdit);
    }
  }

  void _onEdit() {
    if (_titleError != null && _title.text.trim().isNotEmpty) setState(() => _titleError = null);
    setState(() {}); // Cập nhật trạng thái "có thay đổi".
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _newSub.dispose();
    _titleFocus.dispose();
    _subFocus.dispose();
    super.dispose();
  }

  /// Giờ bắt đầu (khung giờ) hoặc hạn (hạn chót): mốc tính giờ nhắc.
  DateTime? get _start => _due?.subtract(Duration(minutes: _duration));
  DateTime? get _remindAt => _start?.subtract(Duration(minutes: _remindBefore));

  bool get _reminderPassed {
    final r = _remindAt;
    return r != null && !r.isAfter(DateTime.now()) && _snooze == null;
  }

  void _setDue(DateTime? d) => setState(() {
        _due = d;
        _snooze = null; // Đổi hạn thì bỏ lần hoãn cũ.
      });

  void _addSub() {
    final t = _newSub.text.trim();
    if (t.isEmpty) return;
    setState(() => _subs = [..._subs, Subtask(title: t)]);
    _newSub.clear();
  }

  Future<EditScope?> _askScope() {
    return showDialog<EditScope>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Áp dụng thay đổi cho'),
        content: const Text('Đây là việc lặp lại. Bạn muốn đổi giờ cho lần nào?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          TextButton(onPressed: () => Navigator.pop(ctx, EditScope.thisOnly), child: const Text('Chỉ lần này')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, EditScope.thisAndFuture),
              child: const Text('Lần này và các lần sau')),
        ],
      ),
    );
  }

  Future<_PastChoice?> _askPastReminder() {
    final dueFuture = _due != null && _due!.isAfter(DateTime.now());
    return showDialog<_PastChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.notifications_paused_rounded),
        title: const Text('Giờ nhắc đã qua'),
        content: Text(
          'Giờ nhắc (${formatDue(_remindAt)}) đã trôi qua nên app không thể nhắc đúng lúc đó. Bạn muốn làm gì?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đổi giờ')),
          if (dueFuture && _remindBefore > 0)
            TextButton(onPressed: () => Navigator.pop(ctx, _PastChoice.atDue), child: const Text('Nhắc đúng hạn')),
          TextButton(onPressed: () => Navigator.pop(ctx, _PastChoice.none), child: const Text('Không nhắc')),
          FilledButton(onPressed: () => Navigator.pop(ctx, _PastChoice.now), child: const Text('Nhắc ngay')),
        ],
      ),
    );
  }

  /// Lưu. Trả về true nếu đã lưu và đóng màn hình.
  Future<bool> _save() async {
    if (_saving) return false; // Chống bấm lặp.
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = 'Hãy nhập tên việc');
      _titleFocus.requestFocus();
      return false;
    }
    final old = widget.task;
    final now = DateTime.now();
    final effRule = _due == null ? RepeatRule.none : _rule;
    final dueChanged = old?.dueAt != _due;
    final ruleChanged = (old?.rule ?? RepeatRule.none) != effRule;
    final remindChanged = (old?.remindBefore ?? 0) != _remindBefore ||
        (old?.durationMin ?? 0) != _duration ||
        _extra.join(',') != (old?.extraReminders ?? const []).join(',');

    var scope = EditScope.thisAndFuture;
    if (old?.id != null && old!.repeats && effRule.repeats && dueChanged && !ruleChanged) {
      final s = await _askScope();
      if (s == null || !mounted) return false;
      scope = s;
    }

    var notifyNow = false;
    final scheduleChanged = old == null || dueChanged || remindChanged || ruleChanged;
    if (scheduleChanged && _reminderPassed && !(old?.done ?? false)) {
      final choice = await _askPastReminder();
      if (choice == null || !mounted) return false;
      if (choice == _PastChoice.atDue) setState(() => _remindBefore = 0);
      notifyNow = choice == _PastChoice.now;
    }

    // Xin quyền đúng lúc đặt lời nhắc đầu tiên.
    if (_due != null && !(old?.done ?? false)) {
      await askReminderPermissionOnce(context);
      if (!mounted) return false;
    }

    _addSub(); // Giữ lại việc con đang gõ dở.
    final task = buildEditedTask(
      old: old,
      now: now,
      title: title,
      description: _desc.text.trim(),
      due: _due,
      rule: _rule,
      remindBefore: _remindBefore,
      priority: _priority,
      tag: _tag,
      keepSnooze: _snooze != null && !dueChanged && !remindChanged,
      scope: scope,
      durationMin: _duration,
      listId: _listId,
      extraReminders: _extra,
    ).copyWith(alarm: _due != null && _alarm, remindWhileWaiting: _depRemind);
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final depsChanged = _deps.length != _deps0.length || !_deps.containsAll(_deps0);
      final (saved, result) = await state.saveTask(task, subs: _subs, notifyNow: notifyNow, deps: depsChanged ? _deps : null);
      final failed = _drafts.isEmpty || saved.id == null ? 0 : await applyAttachmentDrafts(state, saved.id!, _drafts);
      if (_ctxChanged && saved.id != null) await state.setTaskContext(saved.id!, _ctx);
      final msg = describeSchedule(result, state.permission, prefix: _isNew ? 'Đã thêm việc.' : 'Đã lưu.');
      showMessage(messenger, failed > 0 ? '${msg.text} Chưa đính kèm được $failed tệp.' : msg.text, error: msg.error || failed > 0);
      await _close();
      return true;
    } catch (e) {
      // Lưu thất bại: giữ nguyên màn hình và nội dung.
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = friendlyError('lưu việc', e);
        });
      }
      return false;
    }
  }

  Future<void> _close() async {
    if (!mounted) return;
    setState(() => _closing = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmLeave() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lưu thay đổi?'),
        content: const Text('Bạn có thay đổi chưa lưu.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'continue'), child: const Text('Tiếp tục sửa')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('Bỏ thay đổi')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Lưu')),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'discard') await _close();
    if (choice == 'save') await _save();
  }

  Future<void> _delete() async {
    final t = widget.task;
    if (t?.id == null) return;
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await state.deleteTask(t!);
      showMessage(messenger, 'Đã chuyển "${t.title}" vào thùng rác.',
          action: SnackBarAction(label: 'Hoàn tác', onPressed: () => state.restoreTask(t)));
      await _close();
    } catch (e) {
      showMessage(messenger, friendlyError('xoá việc', e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final linkedNote = state.noteById(widget.task?.noteId);
    final now = DateTime.now();
    final dirty = _dirty;
    return PopScope(
      canPop: _closing || !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) _confirmLeave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Đóng',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: Text(_isNew ? 'Việc mới' : 'Sửa việc'),
          actions: [
            if (_isNew)
              IconButton(tooltip: 'Dùng mẫu', icon: const Icon(Icons.dashboard_customize_rounded), onPressed: _useTemplate),
            if (!_isNew)
              IconButton(tooltip: 'Xoá việc', icon: const Icon(Icons.delete_outline_rounded), onPressed: _saving ? null : _delete),
            PopupMenuButton<String>(
              tooltip: 'Thêm thao tác',
              onSelected: (v) {
                if (v == 'template') _saveAsTemplate();
                if (v == 'focus') _startFocus();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'template', child: Text('Lưu làm mẫu')),
                if (!_isNew && state.showFocus && !(widget.task?.done ?? false))
                  const PopupMenuItem(value: 'focus', child: Text('Bắt đầu tập trung cho việc này')),
              ],
            ),
          ],
        ),
        body: Column(children: [
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
              children: [
                TextField(
                  controller: _title,
                  focusNode: _titleFocus,
                  autofocus: _isNew && _title.text.isEmpty,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  maxLines: null,
                  style: context.text.titleMedium,
                  onSubmitted: (_) => _titleFocus.unfocus(),
                  decoration: InputDecoration(
                    labelText: 'Tên việc',
                    hintText: 'Ví dụ: Gọi điện cho mẹ',
                    errorText: _titleError,
                  ),
                ),
                const SizedBox(height: Gap.lg),
                _scheduleSection(now),
                const SizedBox(height: Gap.md),
                Semantics(
                  liveRegion: true,
                  child: InfoBanner(
                    tone: _reminderPassed ? Tone.warning : Tone.info,
                    icon: _due == null
                        ? Icons.notifications_off_rounded
                        : (_reminderPassed ? Icons.notifications_paused_rounded : Icons.notifications_active_rounded),
                    text: scheduleSummary(
                      due: _due,
                      remindBefore: _remindBefore,
                      rule: _due == null ? RepeatRule.none : _rule,
                      anchor: _rule == widget.task?.rule ? widget.task?.anchor : _due,
                      snooze: _snooze,
                      now: now,
                      durationMin: _duration,
                    ),
                    action: _snooze != null
                        ? TextButton(onPressed: () => setState(() => _snooze = null), child: const Text('Bỏ hoãn'))
                        : null,
                  ),
                ),
                if (_overlaps(state) case final o when o.isNotEmpty) ...[
                  const SizedBox(height: Gap.sm),
                  InfoBanner(
                    tone: Tone.warning,
                    icon: Icons.layers_rounded,
                    text: o.length == 1
                        ? 'Trùng giờ với "${o.first.title}". Bạn vẫn lưu được nếu muốn.'
                        : 'Trùng giờ với ${o.length} việc khác. Bạn vẫn lưu được nếu muốn.',
                  ),
                ],
                if (widget.task?.id != null && state.focusMinutesForTask(widget.task!.id!) > 0) ...[
                  const SizedBox(height: Gap.sm),
                  InfoBanner(
                    tone: Tone.info,
                    icon: Icons.timer_rounded,
                    text: 'Đã tập trung ${formatDuration(state.focusMinutesForTask(widget.task!.id!))} cho việc này '
                        '(60 ngày gần đây).',
                  ),
                ],
                if (widget.task?.missedCount case final m? when m > 0 && !(widget.task?.done ?? true)) ...[
                  const SizedBox(height: Gap.sm),
                  InfoBanner(
                    tone: Tone.info,
                    icon: Icons.history_rounded,
                    text: 'Việc lặp này đã bị lỡ $m lần trước đó; app chuyển sang lần gần nhất để không nhắc dồn.',
                  ),
                ],
                const SizedBox(height: Gap.md),
                _detailsToggle(),
                Collapsible(open: _details, child: _detailsSection()),
                if (linkedNote != null) ...[
                  const SizedBox(height: Gap.md),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.sticky_note_2_rounded),
                    title: const Text('Tạo từ ghi chú'),
                    subtitle: Text(linkedNote.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => openNoteEditor(context, linkedNote),
                  ),
                ],
              ],
            ),
          ),
          _saveBar(),
        ]),
      ),
    );
  }

  Widget _scheduleSection(DateTime now) {
    final colors = context.colors;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Thời điểm', style: context.text.titleSmall),
      const SizedBox(height: Gap.sm),
      Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Radii.md),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          ListTile(
            leading: Icon(iconNamed(listOf(context, _listId)?.icon ?? 'list'),
                color: listOf(context, _listId) == null ? null : Color(listOf(context, _listId)!.color)),
            title: const Text('Danh sách'),
            subtitle: Text(listOf(context, _listId)?.name ?? inboxName),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final picked = await pickList(context, _listId);
              if (picked != null) setState(() => _listId = picked == 0 ? null : picked);
            },
          ),
          const Divider(indent: 56),
          ListTile(
            leading: const Icon(Icons.event_rounded),
            title: Text(_duration > 0 ? 'Bắt đầu' : 'Hạn'),
            subtitle: Text(_due == null
                ? 'Chưa đặt'
                : _duration > 0
                    ? '${formatDue(_start, now: now)}–${formatTime(_due!)}'
                    : formatDue(_due, now: now)),
            trailing: _due == null
                ? const Icon(Icons.chevron_right_rounded)
                : IconButton(tooltip: 'Bỏ hạn', icon: const Icon(Icons.close_rounded), onPressed: () => _setDue(null)),
            onTap: () async {
              final d = await pickDateTime(context, initial: _start);
              if (d != null) _setDue(d.add(Duration(minutes: _duration)));
            },
          ),
          if (_due != null) ...[
            const Divider(indent: 56),
            ListTile(
              leading: const Icon(Icons.timelapse_rounded),
              title: const Text('Thời lượng'),
              subtitle: Text(_duration == 0 ? 'Chỉ là hạn chót (không chiếm khung giờ)' : 'Khung giờ ${formatDuration(_duration)}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _pickDuration,
            ),
            const Divider(indent: 56),
            ListTile(
              leading: const Icon(Icons.notifications_none_rounded),
              title: const Text('Nhắc'),
              subtitle: Text(describeReminders([_remindBefore, ..._extra], block: _duration > 0)),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _pickRemind,
            ),
            const Divider(indent: 56),
            ListTile(
              leading: const Icon(Icons.repeat_rounded),
              title: const Text('Lặp lại'),
              subtitle: Text(_rule.repeats ? shortRepeat(_rule, _due) : 'Không lặp'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                final r = await showRepeatEditor(context, _rule, _due!);
                if (r != null) setState(() => _rule = r);
              },
            ),
            const Divider(indent: 56),
            SwitchListTile(
              secondary: const Icon(Icons.alarm_rounded),
              title: const Text('Báo thức'),
              subtitle: Text(context.watch<AppState>().alarmsEnabled
                  ? 'Kêu như đồng hồ báo thức, hiện cả khi khoá màn hình'
                  : 'Kiểu báo thức đang tắt trong Cài đặt, việc này sẽ nhắc như thường'),
              value: _alarm,
              onChanged: (v) => setState(() => _alarm = v),
            ),
          ],
          const Divider(indent: 56),
          _depsTile(),
          if (_deps.isNotEmpty && _due != null)
            SwitchListTile(
              secondary: const SizedBox(width: 24),
              title: const Text('Vẫn nhắc khi đang chờ'),
              subtitle: const Text('Tắt: chỉ đặt lời nhắc khi các việc kia xong'),
              value: _depRemind,
              onChanged: (v) => setState(() => _depRemind = v),
            ),
        ]),
      ),
      const SizedBox(height: Gap.sm),
      Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
        for (final (label, time) in quickTimes(now))
          ActionChip(
            avatar: const Icon(Icons.schedule_rounded, size: 18),
            label: Text(label),
            tooltip: 'Đặt hạn ${formatDue(time, now: now).toLowerCase()}',
            onPressed: () => _setDue(time.add(Duration(minutes: _duration))),
          ),
      ]),
    ]);
  }

  Widget _depsTile() {
    final state = context.watch<AppState>();
    final names = [for (final id in _deps) state.taskById(id)?.title].whereType<String>().toList();
    return ListTile(
      leading: const Icon(Icons.hourglass_top_rounded),
      title: const Text('Chờ việc khác'),
      subtitle: Text(names.isEmpty ? 'Không chờ' : 'Chờ: ${names.join(', ')}', maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        final picked = await showModalBottomSheet<Set<int>>(
          context: context,
          sheetAnimationStyle: context.sheetMotion,
          useSafeArea: true,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => DepsPicker(task: widget.task, selected: _deps),
        );
        if (picked != null) setState(() => _deps = picked);
      },
    );
  }

  /// Chọn một hoặc nhiều mốc nhắc (tối đa 4). Mốc gần giờ nhất là mốc chính
  /// (dùng cho Hoãn và nút trên thông báo); các mốc sớm hơn là mốc nhắc thêm.
  Future<void> _pickRemind() async {
    final picked = await pickReminders(context, current: [_remindBefore, ..._extra], start: _start, block: _duration > 0);
    if (picked == null || picked.isEmpty) return;
    final sorted = [...picked]..sort();
    setState(() {
      _remindBefore = sorted.first;
      _extra = normalizeReminders(sorted.skip(1), primary: sorted.first);
      _snooze = null;
    });
  }

  List<Task> _overlaps(AppState state) {
    if (_due == null || _duration == 0) return const [];
    final probe = Task(id: widget.task?.id ?? -1, title: '', dueAt: _due, durationMin: _duration, createdAt: DateTime.now());
    return state.overlapsWith(probe);
  }

  Future<void> _pickDuration() async {
    final v = await showModalBottomSheet<int>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: Gap.lg),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xs),
            child: Text('Thời lượng', style: Theme.of(ctx).textTheme.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
            child: Text('Có thời lượng thì việc hiện thành khối trên Lịch và nhắc theo giờ bắt đầu.',
                style: Theme.of(ctx).textTheme.bodyMedium),
          ),
          for (final m in durationOptions)
            ListTile(
              leading: Icon(m == _duration ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded),
              title: Text(durationLabel(m)),
              selected: m == _duration,
              onTap: () => Navigator.pop(ctx, m),
            ),
        ]),
      ),
    );
    if (v == null || v == _duration) return;
    setState(() {
      // Giữ nguyên giờ bắt đầu, đổi giờ kết thúc.
      final start = _start;
      _duration = v;
      if (start != null) _due = start.add(Duration(minutes: v));
      _snooze = null;
    });
  }

  Future<void> _useTemplate() async {
    final state = context.read<AppState>();
    final tpl = await pickTemplate(context, state.templates);
    if (tpl == null || !mounted) return;
    setState(() {
      if (_title.text.trim().isEmpty) _title.text = tpl.title;
      if (_desc.text.trim().isEmpty) _desc.text = tpl.description;
      _priority = tpl.priority;
      if (tpl.tag.isNotEmpty) _tag = tpl.tag;
      _remindBefore = tpl.remindBefore;
      final start = _start;
      _duration = tpl.durationMin;
      if (start != null) _due = start.add(Duration(minutes: _duration));
      _subs = [..._subs, for (final c in tpl.checklist) Subtask(title: c)];
      _details = true;
    });
  }

  Future<void> _saveAsTemplate() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = 'Hãy nhập tên việc trước khi lưu làm mẫu');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<AppState>().saveTemplate(TaskTemplate(
            name: title,
            title: title,
            description: _desc.text.trim(),
            priority: _priority,
            tag: _tag,
            remindBefore: _remindBefore,
            durationMin: _duration,
            checklist: [for (final s in _subs) s.title],
          ));
      showMessage(messenger, 'Đã lưu mẫu "$title". Dùng lại khi thêm việc mới.');
    } catch (e) {
      showMessage(messenger, friendlyError('lưu mẫu', e), error: true);
    }
  }

  Future<void> _startFocus() async {
    final t = widget.task;
    if (t?.id == null) return;
    await openFocus(context, taskId: t!.id);
  }

  Widget _detailsToggle() {
    final count = [
      _desc.text.trim().isNotEmpty,
      _priority != Priority.medium,
      _tag.isNotEmpty,
      _subs.isNotEmpty,
      _drafts.isNotEmpty || context.read<AppState>().attachmentsOf(widget.task?.id).isNotEmpty,
      _ctx != null,
    ].where((x) => x).length;
    return Semantics(
      button: true,
      expanded: _details,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => setState(() => _details = !_details),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(children: [
            Icon(Icons.tune_rounded, color: context.colors.primary),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    count == 0 ? 'Thêm chi tiết' : 'Chi tiết ($count)',
                    style: context.text.titleSmall?.copyWith(color: context.colors.primary),
                  ),
                  Text('Mô tả, ưu tiên, nhãn, checklist, đính kèm',
                      style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                ]),
              ),
            ),
            AnimatedRotation(
              turns: _details ? 0.5 : 0,
              duration: context.motion(),
              child: const Icon(Icons.expand_more_rounded),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _detailsSection() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: Gap.sm),
      TextField(
        controller: _desc,
        minLines: 2,
        maxLines: 6,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Mô tả'),
      ),
      const SizedBox(height: Gap.lg),
      Text('Mức ưu tiên', style: context.text.titleSmall),
      const SizedBox(height: Gap.sm),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<Priority>(
          showSelectedIcon: false,
          segments: [
            for (final p in Priority.values) ButtonSegment(value: p, label: Text(priorityLabels[p]!)),
          ],
          selected: {_priority},
          onSelectionChanged: (s) => setState(() => _priority = s.first),
        ),
      ),
      const SizedBox(height: Gap.lg),
      TagPicker(value: _tag, onChanged: (v) => setState(() => _tag = v)),
      const SizedBox(height: Gap.lg),
      Text('Checklist (${_subs.where((s) => s.done).length}/${_subs.length})', style: context.text.titleSmall),
      ReorderableListView(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        onReorderItem: (from, to) => setState(() {
          final list = List.of(_subs);
          final item = list.removeAt(from);
          list.insert(to, item);
          _subs = list;
        }),
        children: [
          for (var i = 0; i < _subs.length; i++)
            Row(
              key: ObjectKey(_subs[i]),
              children: [
                Checkbox(
                  value: _subs[i].done,
                  semanticLabel: _subs[i].title,
                  onChanged: (v) => setState(() {
                    _subs = List.of(_subs)..[i] = _subs[i].copyWith(done: v ?? false);
                  }),
                ),
                Expanded(
                  child: Text(
                    _subs[i].title,
                    style: TextStyle(decoration: _subs[i].done ? TextDecoration.lineThrough : null),
                  ),
                ),
                IconButton(
                  tooltip: 'Xoá mục "${_subs[i].title}"',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() => _subs = List.of(_subs)..removeAt(i)),
                ),
                ReorderableDragStartListener(
                  index: i,
                  child: const SizedBox(
                      width: 48, height: 48, child: Icon(Icons.drag_handle_rounded, semanticLabel: 'Kéo để đổi thứ tự')),
                ),
              ],
            ),
        ],
      ),
      TextField(
        controller: _newSub,
        focusNode: _subFocus,
        textInputAction: TextInputAction.done,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          hintText: 'Thêm mục checklist',
          prefixIcon: const Icon(Icons.add_rounded),
          suffixIcon: IconButton(tooltip: 'Thêm mục', icon: const Icon(Icons.keyboard_return_rounded), onPressed: _addSub),
        ),
        onSubmitted: (_) {
          _addSub();
          _subFocus.requestFocus(); // Giữ bàn phím để nhập mục tiếp theo.
        },
      ),
      // Chỉ hiện khi đã cấu hình AI và đã đăng nhập (GĐ7).
      if (context.read<AppState>().online case final svc? when svc.aiAvailable)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('Chia nhỏ bằng AI'),
            onPressed: () async {
              final steps = await openAiBreakdown(context, svc, title: _title.text, notes: _desc.text);
              if (steps == null || steps.isEmpty || !mounted) return;
              setState(() => _subs = [..._subs, for (final s in steps) Subtask(title: s)]);
            },
          ),
        ),
      const SizedBox(height: Gap.lg),
      ContextPicker(value: _ctx, onChanged: (c) => setState(() => _ctx = c)),
      const SizedBox(height: Gap.lg),
      AttachmentsSection(
        taskId: widget.task?.id,
        drafts: _drafts,
        onDrafts: (d) => setState(() => _drafts = d),
      ),
    ]);
  }

  Widget _saveBar() {
    final colors = context.colors;
    return Material(
      color: colors.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.sm),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_saveError != null) ...[
              InfoBanner(tone: Tone.error, text: '$_saveError Nội dung bạn nhập vẫn được giữ nguyên.'),
              const SizedBox(height: Gap.sm),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Icon(Icons.check_rounded),
                label: Text(_saving ? 'Đang lưu…' : (_isNew ? 'Lưu việc' : 'Lưu thay đổi')),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

enum _PastChoice { now, atDue, none }


/// Chọn các việc mà việc này phải chờ. Việc tạo vòng chờ không chọn được.
class DepsPicker extends StatefulWidget {
  const DepsPicker({super.key, required this.task, required this.selected});
  final Task? task;
  final Set<int> selected;

  @override
  State<DepsPicker> createState() => _DepsPickerState();
}

class _DepsPickerState extends State<DepsPicker> {
  late final Set<int> _sel = {...widget.selected};
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final me = widget.task;
    final open = state.tasks
        .where((t) => !t.done && t.deletedAt == null && t.id != me?.id && matchesQuery(_q, [t.title]))
        .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Chờ việc nào xong?', style: context.text.titleLarge),
            const SizedBox(height: Gap.xs),
            Text('Việc này sẽ mờ đi và ghi "Chờ: …" cho đến khi các việc bạn chọn xong.',
                style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
            const SizedBox(height: Gap.sm),
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Tìm việc', isDense: true),
              onChanged: (v) => setState(() => _q = v),
            ),
          ]),
        ),
        Expanded(
          child: ListView(controller: scroll, children: [
            if (open.isEmpty)
              const Padding(padding: EdgeInsets.all(Gap.xl), child: Text('Không có việc nào chưa xong để chọn.')),
            for (final t in open)
              Builder(builder: (context) {
                final ok = me == null || state.canWaitOn(me, t);
                return CheckboxListTile(
                  value: _sel.contains(t.id),
                  title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: ok ? (t.dueAt == null ? null : Text(formatDue(t.dueAt))) : const Text('Không chọn được: việc đó đang chờ việc này'),
                  onChanged: ok || _sel.contains(t.id)
                      ? (v) => setState(() => v == true ? _sel.add(t.id!) : _sel.remove(t.id))
                      : null,
                );
              }),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(Gap.page),
            child: Row(children: [
              if (_sel.isNotEmpty)
                TextButton(onPressed: () => setState(_sel.clear), child: const Text('Bỏ hết')),
              const Spacer(),
              FilledButton(onPressed: () => Navigator.pop(context, _sel), child: const Text('Xong')),
            ]),
          ),
        ),
      ]),
    );
  }
}
