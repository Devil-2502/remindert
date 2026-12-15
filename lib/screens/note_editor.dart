import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../ui/note_format.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'lock_screen.dart';
import 'note_images.dart';
import 'feedback.dart';
import 'format.dart';
import 'tag_widgets.dart';
import 'task_editor.dart';

/// Mở màn hình soạn ghi chú. [note] = null để tạo ghi chú mới.
///
/// Ghi chú bí mật cần mở khoá (PIN / vân tay) rồi mới giải mã và hiện.
Future<void> openNoteEditor(BuildContext context, Note? note) async {
  var n = note;
  if (n != null && n.secret) {
    if (!await ensureUnlocked(context) || !context.mounted) return;
    try {
      n = await context.read<AppState>().openSecret(n);
    } catch (e) {
      if (context.mounted) showMessage(ScaffoldMessenger.of(context), 'Không mở được ghi chú bí mật này.', error: true);
      return;
    }
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => NoteEditor(note: n)));
}

enum SaveStatus { idle, pending, saving, saved, failed }

/// Trình soạn ghi chú tập trung vào nội dung. Tự lưu sau khi ngừng gõ, khi
/// rời màn hình và khi app chuyển nền. Nếu lưu thất bại, nội dung được giữ
/// làm nháp và khôi phục khi mở lại.
class NoteEditor extends StatefulWidget {
  const NoteEditor({super.key, this.note});
  final Note? note;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  late final _title = TextEditingController(text: widget.note?.title ?? '');
  late final _content = TextEditingController(text: widget.note?.content ?? '');
  final _contentFocus = FocusNode();
  late String _tag = widget.note?.tag ?? '';
  late bool _pinned = widget.note?.pinned ?? false;
  late int _color = widget.note?.color ?? 0;
  late String _notebook = widget.note?.notebook ?? '';
  late bool _secret = widget.note?.secret ?? false;
  String _lastText = '';

  /// Xem dạng đã định dạng (ô checklist bấm được). Mặc định bật khi mở ghi chú
  /// đã có tiêu đề / danh sách / checklist.
  late bool _preview =
      widget.note != null && widget.note!.content.split('\n').any((l) => parseLine(l).kind != LineKind.text);
  late Note? _saved = widget.note;
  SaveStatus _status = SaveStatus.idle;
  bool _restoredDraft = false;
  bool _closing = false;
  Timer? _debounce;
  Future<bool>? _inFlight;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _title.addListener(_changed);
    _lastText = _content.text;
    _content.addListener(_onContent);
    _lifecycle = AppLifecycleListener(onInactive: _flush, onPause: _flush);
    _loadDraft();
  }

  Future<void> _loadDraft() async {
    final draft = await context.read<AppState>().noteDraft(widget.note?.id);
    if (draft == null || !mounted) return;
    final title = draft['title'] as String? ?? '';
    final content = draft['content'] as String? ?? '';
    if (title == _title.text && content == _content.text) return;
    _title.text = title;
    _content.text = content;
    setState(() {
      _tag = draft['tag'] as String? ?? _tag;
      _pinned = draft['pinned'] as bool? ?? _pinned;
      _color = draft['color'] as int? ?? _color;
      _notebook = draft['notebook'] as String? ?? _notebook;
      _restoredDraft = true;
      _status = SaveStatus.pending;
    });
    _schedule();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _lifecycle.dispose();
    _title.dispose();
    _content.dispose();
    _contentFocus.dispose();
    super.dispose();
  }

  bool get _isEmpty => _title.text.trim().isEmpty && _content.text.trim().isEmpty;

  bool get _hasChanges {
    final n = _saved;
    if (n == null) return !_isEmpty;
    final c = _current();
    return c.title != n.title ||
        c.content != n.content ||
        c.tag != n.tag ||
        c.pinned != n.pinned ||
        c.color != n.color ||
        c.notebook != n.notebook ||
        c.secret != n.secret;
  }

  /// Tự thêm ký hiệu khi xuống dòng trong danh sách.
  void _onContent() {
    final text = _content.text;
    if (text == _lastText) return;
    final cursor = _content.selection.baseOffset;
    final cont = continueList(_lastText, text, cursor);
    _lastText = text;
    if (cont != null) {
      final (t, c) = cont;
      _lastText = t;
      _content.value = TextEditingValue(
        text: t,
        selection: TextSelection.collapsed(offset: c),
      );
    }
    _changed();
  }

  void _format(LineKind kind) {
    final sel = _content.selection;
    final offset = sel.isValid ? sel.baseOffset : _content.text.length;
    final (t, c) = toggleLineKind(_content.text, offset, kind);
    _lastText = t;
    _content.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: c),
    );
    _contentFocus.requestFocus();
    _changed();
  }

  void _changed() {
    if (!_hasChanges) return;
    setState(() => _status = SaveStatus.pending);
    _schedule();
  }

  void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), _flush);
  }

  Note _current() {
    final title = _title.text.trim().isEmpty ? 'Ghi chú không tên' : _title.text.trim();
    final base = _saved ?? Note(title: title, updatedAt: DateTime.now());
    return base.copyWith(
      title: title,
      content: _content.text,
      tag: _tag,
      pinned: _pinned,
      color: _color,
      notebook: _notebook,
      secret: _secret,
    );
  }

  /// Lưu ngay nếu có thay đổi. Trả về false nếu lưu thất bại.
  Future<bool> _flush() async {
    _debounce?.cancel();
    if (_inFlight != null) await _inFlight;
    if (!_hasChanges) return true;
    if (_saved == null && _isEmpty) return true;
    final f = _persist();
    _inFlight = f;
    final ok = await f;
    _inFlight = null;
    return ok;
  }

  Future<bool> _persist() async {
    final state = context.read<AppState>();
    final note = _current();
    if (mounted) setState(() => _status = SaveStatus.saving);
    try {
      _saved = await state.saveNote(note);
      await state.clearNoteDraft(widget.note?.id);
      if (mounted) setState(() => _status = SaveStatus.saved);
      return true;
    } catch (e) {
      debugPrint('Không lưu được ghi chú: $e');
      try {
        await state.saveNoteDraft(widget.note?.id, {
          'title': _title.text,
          'content': _content.text,
          'tag': _tag,
          'pinned': _pinned,
          'color': _color,
          'notebook': _notebook,
          'secret': _secret,
        });
      } catch (_) {}
      if (mounted) setState(() => _status = SaveStatus.failed);
      return false;
    }
  }

  Future<void> _leave() async {
    final ok = await _flush();
    if (!mounted) return;
    if (!ok) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Chưa lưu được ghi chú'),
          content: const Text('Nội dung vẫn còn trên màn hình. Bạn muốn ở lại để thử lưu lại hay bỏ thay đổi?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Bỏ thay đổi')),
            FilledButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ở lại')),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    setState(() => _closing = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _convertToTask() async {
    final state = context.read<AppState>();
    final nav = Navigator.of(context);
    if (_isEmpty) return;
    if (_saved == null || _hasChanges) {
      if (!await _persist()) return;
    }
    if (!mounted) return;
    setState(() => _closing = true);
    await WidgetsBinding.instance.endOfFrame;
    nav.pop();
    if (!nav.mounted) return;
    await openTaskEditor(nav.context, state.draftTaskFromNote(_saved!));
  }

  Future<void> _delete() async {
    final note = _saved;
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    _debounce?.cancel();
    setState(() => _closing = true);
    await state.clearNoteDraft(widget.note?.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    if (note?.id == null) return;
    try {
      await state.deleteNote(note!);
    } catch (e) {
      showMessage(messenger, friendlyError('xoá ghi chú', e), error: true);
      return;
    }
    showMessage(
      messenger,
      'Đã xoá ghi chú "${note.title}".',
      action: SnackBarAction(
        label: 'Hoàn tác',
        onPressed: () => state
            .restoreNote(note)
            .catchError((Object e) => showMessage(messenger, friendlyError('khôi phục ghi chú', e), error: true)),
      ),
    );
  }

  /// Chuyển sang / bỏ ghi chú bí mật.
  Future<void> _toggleSecret() async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    if (!_secret) {
      final imgs = _saved?.id == null ? 0 : (state.noteImages[_saved!.id] ?? const []).length;
      if (imgs > 0) {
        showMessage(messenger, 'Ghi chú bí mật chưa hỗ trợ ảnh. Hãy gỡ ảnh trước khi chuyển.');
        return;
      }
      if (!state.lock.hasPin) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Ghi chú bí mật'),
            content: const Text('Ghi chú bí mật được mã hoá trên máy bằng mã PIN của bạn, ẩn khỏi tìm kiếm, widget và thông báo. '
                'Nếu quên PIN, ghi chú này không mở lại được.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Đặt mã PIN')),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        if (!await setPinFlow(context)) return;
      } else if (!await ensureUnlocked(context)) {
        return;
      }
      await state.clearNoteDraft(widget.note?.id);
      setState(() => _secret = true);
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Bỏ bí mật?'),
          content: const Text('Ghi chú sẽ được lưu dạng thường: hiện trong tìm kiếm và có thể hiện trên widget.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Giữ bí mật')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Bỏ bí mật')),
          ],
        ),
      );
      if (ok != true) return;
      setState(() => _secret = false);
    }
    _changed();
    if (await _flush()) showMessage(messenger, _secret ? 'Đã mã hoá ghi chú.' : 'Đã chuyển về ghi chú thường.');
  }

  Future<void> _addImage(ImageSource source) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    if (_secret) {
      showMessage(messenger, 'Ghi chú bí mật chưa hỗ trợ ảnh.');
      return;
    }
    if (_saved?.id == null) {
      if (_isEmpty) _title.text = 'Ghi chú có ảnh';
      if (!await _persist()) return;
    }
    try {
      // Nén: cạnh dài tối đa 1600px, chất lượng 82%.
      final x = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 82);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      final ext = x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      await state.addNoteImage(_saved!.id!, bytes, ext: ext);
      showMessage(messenger, 'Đã thêm ảnh.');
    } catch (e) {
      showMessage(
          messenger,
          source == ImageSource.camera
              ? 'Chưa mở được máy ảnh. Kiểm tra quyền máy ảnh trong Cài đặt của điện thoại.'
              : 'Chưa thêm được ảnh. Thử lại nhé.',
          error: true);
    }
  }

  Future<void> _sortChecklist() async {
    final res = await showChecklistSorter(context, _content.text);
    if (res == null) return;
    _lastText = res;
    _content.text = res;
    _changed();
  }

  Widget _statusLabel() {
    final status = context.status;
    final (icon, text, color) = switch (_status) {
      SaveStatus.idle => (null, '', status.subtle),
      SaveStatus.pending || SaveStatus.saving => (Icons.sync_rounded, 'Đang lưu…', status.subtle),
      SaveStatus.saved => (Icons.cloud_done_rounded, 'Đã lưu', status.done),
      SaveStatus.failed => (Icons.error_outline_rounded, 'Lưu thất bại', context.colors.error),
    };
    if (icon == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: Gap.xs),
          Flexible(
            child: Text(
              text,
              style: context.text.labelMedium?.copyWith(color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickNotebook() async {
    final state = context.read<AppState>();
    final books = state.notebooks;
    final ctrl = TextEditingController();
    final v = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sổ ghi chú', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: Gap.sm),
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.xs,
                children: [
                  ChoiceChip(
                    label: const Text('Không xếp sổ'),
                    selected: _notebook.isEmpty,
                    onSelected: (_) => Navigator.pop(ctx, ''),
                  ),
                  for (final b in books)
                    ChoiceChip(label: Text(b), selected: _notebook == b, onSelected: (_) => Navigator.pop(ctx, b)),
                ],
              ),
              const SizedBox(height: Gap.md),
              TextField(
                controller: ctrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Sổ mới', hintText: 'Ví dụ: Học tập, Công việc'),
                onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
              ),
              const SizedBox(height: Gap.sm),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Chọn')),
              ),
            ],
          ),
        ),
      ),
    );
    ctrl.dispose();
    if (v == null) return;
    setState(() => _notebook = v);
    _changed();
  }

  Future<void> _pickColor() async {
    final v = await showModalBottomSheet<int>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Màu nền', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: Gap.sm),
              Wrap(
                spacing: Gap.sm,
                runSpacing: Gap.sm,
                children: [
                  for (var i = 0; i < noteColorNames.length; i++)
                    ChoiceChip(
                      avatar: CircleAvatar(
                        radius: 10,
                        backgroundColor: noteBackground(ctx, i) ?? Theme.of(ctx).colorScheme.surfaceContainerLow,
                      ),
                      label: Text(noteColorNames[i]),
                      selected: _color == i,
                      onSelected: (_) => Navigator.pop(ctx, i),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (v == null) return;
    setState(() => _color = v);
    _changed();
  }

  Widget _toolbar() {
    Widget b(IconData icon, String tip, LineKind k) => IconButton(
      tooltip: tip,
      icon: Icon(icon),
      onPressed: () {
        if (_preview) setState(() => _preview = false);
        _format(k);
      },
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Gap.xs),
      child: Row(
        children: [
          b(Icons.title_rounded, 'Tiêu đề cho dòng này', LineKind.heading),
          b(Icons.format_list_bulleted_rounded, 'Gạch đầu dòng', LineKind.bullet),
          b(Icons.checklist_rounded, 'Mục checklist', LineKind.todo),
          if (_content.text.split('\n').where((l) => parseLine(l).kind == LineKind.todo || parseLine(l).kind == LineKind.done).length > 1)
            IconButton(tooltip: 'Sắp xếp checklist', icon: const Icon(Icons.swap_vert_rounded), onPressed: _sortChecklist),
          if (!_secret) ...[
            IconButton(tooltip: 'Thêm ảnh từ thư viện', icon: const Icon(Icons.photo_library_outlined), onPressed: () => _addImage(ImageSource.gallery)),
            IconButton(tooltip: 'Chụp ảnh', icon: const Icon(Icons.photo_camera_outlined), onPressed: () => _addImage(ImageSource.camera)),
          ],
          IconButton(tooltip: 'Màu nền', icon: const Icon(Icons.palette_rounded), onPressed: _pickColor),
        ],
      ),
    );
  }

  /// Sổ và nhãn: nằm ngay dưới tiêu đề, không chiếm thanh định dạng.
  Widget _metaRow() => Padding(
        padding: const EdgeInsets.only(bottom: Gap.sm),
        child: Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
          ActionChip(
            avatar: const Icon(Icons.folder_rounded, size: 18),
            label: Text(_notebook.isEmpty ? 'Chọn sổ' : _notebook, overflow: TextOverflow.ellipsis),
            tooltip: 'Chọn sổ ghi chú',
            onPressed: _pickNotebook,
          ),
          ActionChip(
            avatar: _tag.isEmpty ? const Icon(Icons.label_outline_rounded, size: 18) : TagDot(_tag),
            label: Text(_tag.isEmpty ? 'Thêm nhãn' : _tag, overflow: TextOverflow.ellipsis),
            tooltip: 'Đổi nhãn',
            onPressed: () async {
              final t = await showTagChooser(context);
              if (t != null) {
                setState(() => _tag = t);
                _changed();
              }
            },
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final bg = noteBackground(context, _color);
    final linked = _saved?.id == null
        ? const <Task>[]
        : context.select<AppState, List<Task>>((s) => s.tasks.where((t) => t.noteId == _saved!.id).toList());
    return PopScope(
      canPop: _closing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          leading: BackButton(onPressed: _leave),
          titleSpacing: 0,
          title: _statusLabel(),
          actions: [
            IconButton(
              tooltip: _preview ? 'Sửa nội dung' : 'Xem dạng đã định dạng',
              icon: Icon(_preview ? Icons.edit_rounded : Icons.visibility_rounded),
              onPressed: () => setState(() {
                _preview = !_preview;
                if (!_preview) _contentFocus.requestFocus();
              }),
            ),
            IconButton(
              tooltip: _pinned ? 'Bỏ ghim' : 'Ghim lên đầu',
              isSelected: _pinned,
              icon: const Icon(Icons.push_pin_rounded),
              selectedIcon: const Icon(Icons.push_pin_rounded),
              onPressed: () {
                setState(() => _pinned = !_pinned);
                _changed();
              },
            ),
            PopupMenuButton<String>(
              tooltip: 'Thêm thao tác',
              onSelected: (v) => switch (v) {
                'task' => _convertToTask(),
                'secret' => _toggleSecret(),
                _ => _delete(),
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'secret',
                  child: ListTile(
                    leading: Icon(_secret ? Icons.lock_open_rounded : Icons.lock_rounded),
                    title: Text(_secret ? 'Bỏ bí mật' : 'Chuyển thành ghi chú bí mật'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'task',
                  child: ListTile(leading: Icon(Icons.add_task_rounded), title: Text('Biến thành việc cần làm')),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: ListTile(leading: Icon(Icons.delete_outline_rounded), title: Text('Xoá ghi chú')),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            if (_restoredDraft)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
                child: InfoBanner(
                  tone: Tone.info,
                  icon: Icons.restore_rounded,
                  text: 'Đã khôi phục nội dung chưa lưu từ lần trước.',
                  action: TextButton(
                    onPressed: () => setState(() => _restoredDraft = false),
                    child: const Text('Đã hiểu'),
                  ),
                ),
              ),
            if (_status == SaveStatus.failed)
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
                child: InfoBanner(
                  tone: Tone.error,
                  text: 'Chưa lưu được vào máy. Nội dung vẫn được giữ trên màn hình và trong bản nháp.',
                  action: TextButton(onPressed: _flush, child: const Text('Thử lưu lại')),
                ),
              ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xl),
                children: [
                  TextField(
                    controller: _title,
                    autofocus: widget.note == null,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _contentFocus.requestFocus(),
                    style: context.text.titleLarge,
                    decoration: const InputDecoration(
                      hintText: 'Tiêu đề',
                      filled: false,
                      border: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: Gap.md),
                    ),
                  ),
                  _metaRow(),
                  if (_preview)
                    Semantics(
                      hint: 'Chạm vào chữ để sửa',
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _preview = false),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 200),
                          child: NotePreview(
                            content: _content.text,
                            maxLines: 100000,
                          full: true,
                            color: context.colors.onSurface,
                            onToggle: (i) {
                              final t = toggleTodoAt(_content.text, i);
                              _lastText = t;
                              _content.text = t;
                            },
                          ),
                        ),
                      ),
                    )
                  else
                    TextField(
                      controller: _content,
                      focusNode: _contentFocus,
                      minLines: 10,
                      maxLines: null,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      style: context.text.bodyLarge?.copyWith(height: 1.5),
                      decoration: const InputDecoration(
                        hintText: 'Viết ghi chú… (dùng thanh công cụ bên dưới cho tiêu đề, danh sách, checklist)',
                        hintMaxLines: 3,
                        filled: false,
                        border: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (_secret)
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.md),
                      child: Row(children: [
                        Icon(Icons.lock_rounded, size: 16, color: context.status.subtle),
                        const SizedBox(width: Gap.xs),
                        Expanded(
                          child: Text('Ghi chú bí mật · mã hoá trên máy',
                              style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                        ),
                      ]),
                    ),
                  if (_saved?.id != null && !_secret) NoteImages(noteId: _saved!.id!),
                  if (linked.isNotEmpty) ...[
                    SectionHeader('Việc tạo từ ghi chú này', count: linked.length, icon: Icons.link_rounded),
                    for (final t in linked)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(t.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded),
                        title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: t.dueAt == null ? null : Text(formatDue(t.dueAt)),
                        onTap: () => openTaskEditor(context, t),
                      ),
                  ],
                ],
              ),
            ),
            // 5.1: thanh định dạng nổi (viên thuốc) phía trên bàn phím.
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xs, Gap.md, Gap.sm),
                child: Material(
                  color: context.colors.surfaceContainerHigh,
                  elevation: 3,
                  shadowColor: Colors.black26,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: _toolbar(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
