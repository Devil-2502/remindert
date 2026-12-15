import 'dart:async';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/suggest_times.dart';
import '../data/models.dart';
import '../data/planner_models.dart';
import '../data/platform_bridge.dart';
import '../data/quick_parse.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'feedback.dart';
import 'format.dart';
import 'pickers.dart';
import 'task_editor.dart';
import 'list_widgets.dart';
import 'templates.dart';

/// Mở bảng thêm nhanh. [day]: ngày đang xem (Lịch / dải tuần) để gợi ý hạn.
/// [at]: giờ cụ thể (chạm vào một ô giờ trên Lịch).
/// [voice]: mở và bắt đầu nghe ngay (từ menu nhanh của nút +).
Future<void> showQuickAdd(BuildContext context, {DateTime? day, DateTime? at, int? listId, bool voice = false}) {
  final glass = context.glassOn;
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    // 5.1: kính mờ vừa phải cho thanh nhập nhanh (tắt được trong Cài đặt).
    backgroundColor: glass ? Theme.of(context).colorScheme.surfaceContainerLow.withValues(alpha: .86) : null,
    builder: (_) => QuickAddSheet(day: day, at: at, listId: listId, voice: voice),
  );
}

/// 5.1: ô nhập tô sáng phần ngày giờ app đã hiểu (vd. "mai 9h").
class ParsedHighlightController extends TextEditingController {
  String highlight = '';
  Color? color;
  Color? background;

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final h = highlight;
    final i = h.isEmpty ? -1 : text.toLowerCase().indexOf(h.toLowerCase());
    // Đang gõ dấu (IME đang ghép chữ): để hệ thống tự vẽ, tránh lệch con trỏ.
    if (i < 0 || (withComposing && value.composing.isValid)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    return TextSpan(
      style: style,
      children: [
        TextSpan(text: text.substring(0, i)),
        TextSpan(
          text: text.substring(i, i + h.length),
          style: TextStyle(color: color, backgroundColor: background, fontWeight: FontWeight.w600),
        ),
        TextSpan(text: text.substring(i + h.length)),
      ],
    );
  }
}

/// Bảng thêm nhanh: gõ một câu như "Họp nhóm mai 9h", xem app hiểu thế nào,
/// sửa nếu cần rồi Lưu. Câu mơ hồ thì hỏi lại thay vì đoán.
class QuickAddSheet extends StatefulWidget {
  const QuickAddSheet({super.key, this.day, this.at, this.listId, this.voice = false});
  final bool voice;
  final DateTime? day;
  final DateTime? at;
  final int? listId;

  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<QuickAddSheet> {
  final _ctrl = ParsedHighlightController();

  /// Chip "Ưu tiên cao": null = theo câu gõ ("!!", "gấp"), còn lại là người dùng bấm.
  bool? _highChoice;

  bool get _high => _highChoice ?? (!_manualSet && !_ignoreParsed && _parsed.high);
  late int? _listId = widget.listId;
  final _focus = FocusNode();
  Timer? _draftTimer;
  bool _saving = false;
  bool _saved = false;

  /// Hạn chọn bằng nút (ưu tiên hơn câu đã đọc).
  late DateTime? _manual = widget.at;
  late bool _manualSet = widget.at != null;

  /// Bỏ qua phần thời gian đã đọc (giữ nguyên chữ trong tên).
  bool _ignoreParsed = false;
  DateTime? _choice; // Lựa chọn khi câu mơ hồ.
  TaskTemplate? _template;
  String? _error;
  bool _fromVoice = false; // Câu do giọng nói đưa vào: viết hoa chữ đầu tên việc.
  bool _listening = false;
  bool _scanning = false;
  bool _multiMode = false; // Chế độ Brain Dump: dán/gõ nhiều việc một lúc.

  late final AppState _state = context.read<AppState>();

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onChanged);
    if (widget.voice) WidgetsBinding.instance.addPostFrameCallback((_) => _voice());
    _state.quickAddDraft().then((d) {
      if (mounted && d.isNotEmpty && _ctrl.text.isEmpty) {
        _ctrl.text = d;
        _ctrl.selection = TextSelection.collapsed(offset: d.length);
      }
    });
  }

  void _onChanged() {
    setState(() {
      _choice = null;
      _error = null;
    });
    _draftTimer?.cancel();
    final text = _ctrl.text;
    _draftTimer = Timer(const Duration(milliseconds: 400), () {
      if (!_saved) _state.saveQuickAddDraft(text);
    });
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    // Đóng bảng khi còn chữ: giữ bản nháp để lần sau mở lại.
    if (!_saved) _state.saveQuickAddDraft(_ctrl.text);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  QuickParse get _parsed => parseQuickAdd(_ctrl.text, DateTime.now());

  /// Ngày mặc định theo ngữ cảnh (đang xem một ngày khác hôm nay).
  DateTime? get _contextDue {
    final d = widget.day;
    if (d == null || isSameDay(d, DateTime.now())) return null;
    return DateTime(d.year, d.month, d.day, 9);
  }

  /// Hạn sẽ lưu; null nếu không có. Ném [StateError] nếu còn mơ hồ.
  DateTime? get _due {
    if (_manualSet) return _manual;
    final p = _parsed;
    if (!_ignoreParsed && p.hasTime) {
      if (p.due != null) return p.due;
      if (_choice != null) return _choice;
      throw StateError('ambiguous');
    }
    return _contextDue;
  }

  String get _title {
    final p = _parsed;
    var raw = (!_manualSet && !_ignoreParsed && p.understood) ? p.title : _ctrl.text.trim();
    if (_fromVoice) raw = capitalizeFirst(raw);
    return raw.isEmpty ? (_template?.title ?? '') : raw;
  }

  Task _buildTask() {
    final tpl = _template;
    final due = _due;
    final p = _parsed;
    final useParsed = !_manualSet && !_ignoreParsed;
    // 5.2.1: thời lượng, lặp lại và ưu tiên cũng đọc từ câu gõ.
    final parsedDur = useParsed ? p.durationMin : 0;
    final dur = due == null ? 0 : (parsedDur > 0 ? parsedDur : (tpl?.durationMin ?? 0));
    final rule = useParsed && due != null ? p.rule : RepeatRule.none;
    final end = due == null || dur == 0 ? due : due.add(Duration(minutes: dur));
    return Task(
      title: _title,
      description: tpl?.description ?? '',
      priority: _high ? Priority.high : (tpl?.priority ?? Priority.medium),
      tag: tpl?.tag ?? '',
      remindBefore: due == null ? 0 : (tpl?.remindBefore ?? 0),
      durationMin: dur,
      dueAt: end,
      rule: rule,
      repeatAnchor: rule.repeats ? end : null,
      occurrenceAt: rule.repeats ? end : null,
      listId: _listId,
      createdAt: DateTime.now(),
    );
  }

  Future<void> _saveBatch(List<QuickParse> items) async {
    if (_saving || items.isEmpty) return;
    final hasAnyDue = items.any((p) => p.due != null || p.candidates.isNotEmpty);
    if (hasAnyDue) {
      await askReminderPermissionOnce(context);
      if (!mounted) return;
    }
    setState(() => _saving = true);
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    var added = 0;
    try {
      for (final p in items) {
        final rawTitle = p.title.trim();
        if (rawTitle.isEmpty) continue;
        final due = p.due ?? (p.candidates.isNotEmpty ? p.candidates.first : _contextDue);
        final dur = p.durationMin;
        final end = due != null && dur > 0 ? due.add(Duration(minutes: dur)) : due;
        final rule = end == null ? RepeatRule.none : p.rule;
        final t = Task(
          title: rawTitle,
          dueAt: end,
          durationMin: dur,
          remindBefore: 0,
          priority: (_high || p.high) ? Priority.high : Priority.medium,
          rule: rule,
          repeatAnchor: rule.repeats ? end : null,
          occurrenceAt: rule.repeats ? end : null,
          listId: _listId,
          createdAt: DateTime.now(),
        );
        await state.saveTask(t);
        added++;
      }
      _saved = true;
      await state.saveQuickAddDraft('');
      nav.pop();
      showMessage(messenger, 'Đã tách và thêm $added việc từ Brain Dump.');
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '${friendlyError('lưu nhiều việc', e)} Chữ bạn gõ vẫn được giữ.';
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_title.isEmpty) {
      setState(() => _error = 'Hãy nhập việc cần làm');
      _focus.requestFocus();
      return;
    }
    final Task task;
    try {
      task = _buildTask();
    } on StateError {
      setState(() => _error = 'Chọn một giờ bên dưới (hoặc bỏ giờ) trước khi lưu');
      return;
    }
    if (task.dueAt != null) {
      await askReminderPermissionOnce(context);
      if (!mounted) return;
    }
    setState(() => _saving = true);
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final subs = [for (final c in _template?.checklist ?? const <String>[]) Subtask(title: c)];
      final (_, result) = await state.saveTask(task, subs: subs);
      _saved = true;
      await state.saveQuickAddDraft('');
      final msg = describeSchedule(result, state.permission, prefix: 'Đã thêm "${task.title}".');
      nav.pop();
      showMessage(messenger, msg.text, error: msg.error);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '${friendlyError('lưu việc', e)} Chữ bạn gõ vẫn được giữ.';
        });
      }
    }
  }

  Future<void> _moreDetails() async {
    Task prefill;
    try {
      prefill = _buildTask();
    } on StateError {
      prefill = _buildTask0();
    }
    final checklist = _template?.checklist ?? const <String>[];
    _saved = true; // Nội dung chuyển sang màn chi tiết (màn đó tự hỏi khi thoát).
    await context.read<AppState>().saveQuickAddDraft('');
    if (!mounted) return;
    final nav = Navigator.of(context);
    final rootContext = nav.context;
    nav.pop();
    if (rootContext.mounted) await openTaskEditor(rootContext, null, prefill: prefill, checklist: checklist);
  }

  Task _buildTask0() => Task(title: _title, listId: _listId, priority: _high ? Priority.high : Priority.medium, createdAt: DateTime.now());

  /// Quét chữ tiếng Việt từ ảnh chụp màn hình / lịch học / hoá đơn (100% offline bằng ML Kit).
  Future<void> _scanImage() async {
    if (_scanning || _saving) return;
    setState(() {
      _scanning = true;
      _error = null;
    });
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;
      final text = await PlatformBridge.instance.recognizeImageText(picked.path);
      if (!mounted) return;
      final clean = (text ?? '').trim();
      if (clean.isEmpty) {
        setState(() => _error = 'Không đọc thấy chữ rõ trong ảnh này. Hãy thử ảnh nét hơn.');
        return;
      }
      final prev = _ctrl.text.trim();
      final merged = prev.isEmpty ? clean : '$prev\n$clean';
      setState(() {
        _ctrl.text = merged;
        _ctrl.selection = TextSelection.collapsed(offset: merged.length);
        _ignoreParsed = false;
        if (merged.contains('\n')) _multiMode = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError('quét chữ từ ảnh', e));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  /// Nói thay vì gõ: dùng bộ nhận dạng tiếng Việt của điện thoại. App không
  /// tự ghi âm. Kết quả chỉ được điền vào ô để người dùng xem và sửa trước khi lưu.
  Future<void> _voice() async {
    if (_listening) return;
    final state = context.read<AppState>();
    if (!state.voiceExplained) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Nói để thêm việc'),
          content: const Text(
            'Bạn nói một câu như "mai 8 giờ họp nhóm". Điện thoại sẽ chuyển giọng nói thành chữ bằng dịch vụ nhận dạng của máy '
            '(ưu tiên xử lý ngay trên máy nếu có). Lần đầu, điện thoại có thể hỏi quyền micro.\n\n'
            'Chữ sẽ hiện ra để bạn xem và sửa trước khi lưu. Không cho phép micro thì bạn vẫn gõ như bình thường.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Bắt đầu nói')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await state.setVoiceExplained();
    }
    setState(() {
      _listening = true;
      _error = null;
    });
    try {
      final text = await PlatformBridge.instance.recognizeSpeech(prompt: 'Nói việc cần nhớ, ví dụ "mai 8 giờ họp nhóm"');
      if (!mounted) return;
      if (text == null || text.trim().isEmpty) {
        setState(() => _error = 'Chưa nghe rõ. Bạn thử nói lại hoặc gõ nhé.');
      } else {
        _ctrl.text = text.trim();
        _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
        setState(() {
          _fromVoice = true;
          _ignoreParsed = false;
        });
      }
    } on SpeechUnavailable {
      if (mounted) {
        setState(() => _error = 'Điện thoại này chưa có dịch vụ nhận dạng giọng nói (hoặc micro bị chặn). Bạn vẫn gõ được như bình thường.');
      }
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  void _setManual(DateTime? d) => setState(() {
    _manual = d;
    _manualSet = true;
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final p = _parsed;
    final dumpItems = _manualSet ? const <QuickParse>[] : parseBrainDump(_ctrl.text, now);
    final hasDump = dumpItems.length >= 2;
    final showParsed = !hasDump && !_manualSet && !_ignoreParsed && p.understood && _ctrl.text.trim().isNotEmpty;
    final state = context.watch<AppState>();
    _ctrl
      ..highlight = showParsed ? p.matched : ''
      ..color = context.colors.primary
      ..background = context.colors.primaryContainer.withValues(alpha: .7);
    // 5.4.1: nút Lưu nằm ngoài phần cuộn nên luôn ở ngay trên bàn phím.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: Gap.sm, children: [
                    Text('Thêm nhanh', style: context.text.titleLarge),
                    FilterChip(
                      avatar: const Icon(Icons.playlist_add_rounded, size: 17),
                      label: const Text('Nhiều việc'),
                      selected: _multiMode || hasDump,
                      visualDensity: VisualDensity.compact,
                      onSelected: (v) => setState(() => _multiMode = v),
                    ),
                  ]),
                  const SizedBox(height: Gap.sm),
                  TextField(
                    controller: _ctrl,
                    focusNode: _focus,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    keyboardType: _multiMode ? TextInputType.multiline : TextInputType.text,
                    textInputAction: _multiMode ? TextInputAction.newline : TextInputAction.done,
                    onSubmitted: _multiMode ? null : (_) => _save(),
                    inputFormatters: _multiMode ? null : [_EnterToSave(_save)],
                    maxLines: _multiMode || hasDump ? 5 : 3,
                    minLines: _multiMode ? 2 : 1,
                    decoration: InputDecoration(
                      labelText: _multiMode ? 'Dán hoặc gõ mỗi dòng 1 việc' : 'Việc cần làm',
                      hintText: _multiMode ? '8h họp nhóm\n10h30 gửi báo cáo\nChiều 4h đi siêu thị' : 'Ví dụ: Họp nhóm mai 9h',
                      errorText: _error,
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: _scanning ? 'Đang quét ảnh…' : 'Quét ảnh lịch / tin nhắn (offline)',
                            icon: _scanning
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.document_scanner_rounded),
                            onPressed: _scanning || _listening || _saving ? null : _scanImage,
                          ),
                          IconButton(
                            tooltip: _listening ? 'Đang nghe' : 'Nói để thêm việc',
                            icon: Icon(_listening ? Icons.graphic_eq_rounded : Icons.mic_none_rounded),
                            onPressed: _listening || _scanning || _saving ? null : _voice,
                          ),
                        ],
                      ),
                      errorMaxLines: 3,
                    ),
                  ),
                  const SizedBox(height: Gap.sm),
                  // Brain Dump offline: tự nhận diện khi dán / gõ nhiều việc cùng lúc.
                  if (hasDump)
                    _brainDumpPreview(now, dumpItems)
                  else ...[
                    // Kết quả đọc câu: luôn hiện để người dùng xác nhận.
                    Semantics(liveRegion: true, child: _summary(now, p, showParsed)),
                    if (showParsed && p.ambiguous) ...[
                      const SizedBox(height: Gap.xs),
                      Wrap(
                        spacing: Gap.sm,
                        runSpacing: Gap.xs,
                        children: [
                          for (final c in p.candidates)
                            ChoiceChip(
                              label: Text(formatDue(c, now: now)),
                              selected: _choice == c,
                              onSelected: (_) => setState(() {
                                _choice = c;
                                _error = null;
                              }),
                            ),
                        ],
                      ),
                    ],
                  ],
                  const SizedBox(height: Gap.md),
                  Text('Thời gian', style: context.text.labelLarge),
                  const SizedBox(height: Gap.xs),
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.xs,
                    children: [
                      for (final (label, time) in quickAddChips(now))
                        ChoiceChip(label: Text(label), selected: _manualSet && _manual == time, onSelected: (_) => _setManual(time)),
                      // 5.1: giờ bạn hay đặt (học từ việc đã tạo, chỉ trên máy).
                      for (final m in suggestReminderMinutes(context.read<AppState>().tasks, now))
                        ChoiceChip(
                          avatar: const Icon(Icons.auto_awesome_rounded, size: 16),
                          tooltip: 'Giờ bạn hay đặt nhắc',
                          label: Text('Giờ quen ${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}'),
                          selected: _manualSet && _manual == nextAtMinute(now, m),
                          onSelected: (_) => _setManual(nextAtMinute(now, m)),
                        ),
                      ActionChip(
                        avatar: const Icon(Icons.edit_calendar_rounded, size: 18),
                        label: const Text('Chọn giờ…'),
                        onPressed: () async {
                          final d = await pickDateTime(context, initial: _due0());
                          if (d != null) _setManual(d);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.xs,
                    children: [
                      FilterChip(
                        avatar: Icon(Icons.flag_rounded, size: 18, color: context.status.high),
                        label: const Text('Ưu tiên cao'),
                        selected: _high,
                        onSelected: (v) => setState(() => _highChoice = v),
                      ),
                      Builder(
                        builder: (context) {
                          final list = state.listById(_listId);
                          return ActionChip(
                            avatar: Icon(
                              list == null ? Icons.inbox_rounded : iconNamed(list.icon),
                              size: 18,
                              color: list == null ? null : Color(list.color),
                            ),
                            label: Text(list?.name ?? inboxName),
                            tooltip: 'Chọn danh sách',
                            onPressed: () async {
                              final picked = await pickList(context, _listId);
                              if (picked != null) setState(() => _listId = picked == 0 ? null : picked);
                            },
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.md),
                  Text('Mẫu', style: context.text.labelLarge),
                  const SizedBox(height: Gap.xs),
                  Wrap(
                    spacing: Gap.sm,
                    runSpacing: Gap.xs,
                    children: [
                      for (final t in state.templates.take(4))
                        FilterChip(
                          avatar: Icon(iconNamed(t.icon), size: 18),
                          label: Text(t.name),
                          selected: _template == t,
                          onSelected: (v) => setState(() => _template = v ? t : null),
                        ),
                      if (state.templates.length > 4)
                        ActionChip(
                          label: const Text('Mẫu khác…'),
                          onPressed: () async {
                            final t = await pickTemplate(context, state.templates);
                            if (t != null) setState(() => _template = t);
                          },
                        ),
                    ],
                  ),
                  if (_template != null && _template!.checklist.isNotEmpty) ...[
                    const SizedBox(height: Gap.xs),
                    Text(
                      'Kèm checklist: ${_template!.checklist.join(', ')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(color: context.status.subtle),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.lg),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : _moreDetails,
                    child: const Text('Thêm chi tiết', textAlign: TextAlign.center),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving ? null : (hasDump ? () => _saveBatch(dumpItems) : _save),
                    icon: Icon(hasDump ? Icons.done_all_rounded : Icons.check_rounded),
                    label: Text(_saving ? 'Đang lưu…' : (hasDump ? 'Lưu ${dumpItems.length} việc' : 'Lưu')),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  DateTime? _due0() {
    try {
      return _due;
    } on StateError {
      return null;
    }
  }

  Widget _brainDumpPreview(DateTime now, List<QuickParse> items) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: .32),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: colors.primary.withValues(alpha: .32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.auto_awesome_rounded, size: 18, color: colors.primary),
            const SizedBox(width: Gap.xs),
            Expanded(
              child: Text(
                'Tự động tách thành ${items.length} việc (offline)',
                style: context.text.titleSmall?.copyWith(color: colors.primary, fontWeight: FontWeight.w700),
              ),
            ),
          ]),
          const SizedBox(height: Gap.xs),
          for (final item in items.take(5))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('• ', style: context.text.bodyMedium?.copyWith(color: colors.primary, fontWeight: FontWeight.w700)),
                Expanded(
                  child: Text(
                    item.due != null
                        ? '${item.title} · ${formatDue(item.due, now: now)}'
                        : item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall,
                  ),
                ),
              ]),
            ),
          if (items.length > 5)
            Text('… và ${items.length - 5} việc nữa', style: context.text.labelSmall?.copyWith(color: context.status.subtle)),
        ],
      ),
    );
  }

  Widget _summary(DateTime now, QuickParse p, bool showParsed) {
    final colors = context.colors;
    String text;
    IconData icon;
    Widget? action;
    if (_manualSet) {
      icon = Icons.event_rounded;
      text = _manual == null ? 'Không đặt hạn' : 'Hạn: ${formatDue(_manual, now: now)}';
      action = TextButton(onPressed: () => setState(() => _manualSet = false), child: const Text('Bỏ'));
    } else if (showParsed) {
      icon = Icons.auto_awesome_rounded;
      if (p.ambiguous) {
        text = 'Hiểu "${p.matched}" là giờ nào? Chọn một:';
      } else {
        text = 'Tên: "$_title"';
        if (p.due != null) {
          text += ' · Hạn: ${formatDue(p.due, now: now)}';
          if (p.past) text += ' (đã qua)';
        }
        if (p.durationMin > 0 && p.due != null) text += ' · ${formatDuration(p.durationMin)}';
        if (p.rule.repeats && p.due != null) text += ' · ${p.rule.describe(p.due!)}';
        if (p.high) text += ' · Ưu tiên cao';
      }
      action = TextButton(onPressed: () => setState(() => _ignoreParsed = true), child: const Text('Không phải giờ'));
    } else if (_contextDue != null) {
      icon = Icons.event_rounded;
      text = 'Hạn: ${formatDue(_contextDue, now: now)} (ngày đang xem)';
      action = TextButton(onPressed: () => _setManual(null), child: const Text('Bỏ'));
    } else {
      icon = Icons.info_outline_rounded;
      text = 'Gõ kèm thời gian như "mai 9h", "tối nay", "thứ 6 14h" hoặc chọn bên dưới.';
      if (_ignoreParsed && p.understood) {
        action = TextButton(onPressed: () => setState(() => _ignoreParsed = false), child: const Text('Đọc lại giờ'));
      }
    }
    final active = _manualSet || showParsed || _contextDue != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xs, Gap.xs, Gap.xs),
      decoration: BoxDecoration(
        color: active ? colors.primaryContainer.withValues(alpha: .35) : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: (active ? colors.primary : colors.outlineVariant).withValues(alpha: active ? .28 : .6)),
      ),
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: Gap.sm),
            child: Icon(icon, size: 18, color: colors.primary),
          ),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                  child: Text(text, style: context.text.bodyMedium),
                ),
                ?action,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 5.4.1: bàn phím một số máy (Samsung) vẫn chèn xuống dòng khi bấm Enter:
/// bỏ ký tự xuống dòng và coi như bấm Lưu.
class _EnterToSave extends TextInputFormatter {
  _EnterToSave(this.onEnter);
  final VoidCallback onEnter;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (!newValue.text.contains('\n')) return newValue;
    // Dán đoạn văn nhiều dòng (Brain Dump): giữ nguyên xuống dòng để tự tách nhiều việc.
    if (newValue.text.length - oldValue.text.length > 1) return newValue;
    final text = newValue.text.replaceAll('\n', ' ').trimRight();
    WidgetsBinding.instance.addPostFrameCallback((_) => onEnter());
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
