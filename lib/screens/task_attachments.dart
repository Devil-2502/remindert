import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/attachments.dart';
import '../data/platform_bridge.dart';
import '../ui/theme.dart';
import 'feedback.dart';

/// 5.4: tệp đính kèm chưa lưu (việc mới chưa có mã). Được gắn sau khi lưu việc.
class AttachmentDraft {
  const AttachmentDraft({this.bytes, this.path, required this.name, required this.kind, this.durationMs = 0});
  final List<int>? bytes;
  final String? path; // Bản ghi âm đã nằm sẵn trong thư mục đính kèm.
  final String name;
  final AttachKind kind;
  final int durationMs;

  int get size => bytes?.length ?? 0;
}

/// Gắn các bản nháp vào việc [taskId] vừa lưu. Trả về số tệp gắn lỗi.
Future<int> applyAttachmentDrafts(AppState state, int taskId, List<AttachmentDraft> drafts) async {
  var failed = 0;
  for (final d in drafts) {
    try {
      if (d.path != null) {
        await state.addRecording(taskId, d.path!, d.durationMs);
      } else if (d.bytes != null) {
        await state.addAttachment(taskId, d.bytes!, name: d.name, kind: d.kind);
      }
    } catch (_) {
      failed++;
    }
  }
  return failed;
}

/// Phần "Đính kèm" trong màn sửa việc: ảnh, tệp, ghi âm.
class AttachmentsSection extends StatelessWidget {
  const AttachmentsSection({super.key, required this.taskId, required this.drafts, required this.onDrafts});
  final int? taskId;
  final List<AttachmentDraft> drafts;
  final ValueChanged<List<AttachmentDraft>> onDrafts;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final saved = state.attachmentsOf(taskId);
    final count = saved.length + drafts.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(count == 0 ? 'Đính kèm' : 'Đính kèm ($count)', style: context.text.titleSmall),
      const SizedBox(height: Gap.xs),
      for (final a in saved) _SavedTile(a: a),
      for (var i = 0; i < drafts.length; i++)
        _DraftTile(d: drafts[i], onRemove: () => onDrafts(List.of(drafts)..removeAt(i))),
      if (count < maxAttachmentsPerTask)
        Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
          ActionChip(
            avatar: const Icon(Icons.image_rounded, size: 18),
            label: const Text('Ảnh'),
            onPressed: () => _addImage(context, ImageSource.gallery),
          ),
          ActionChip(
            avatar: const Icon(Icons.photo_camera_rounded, size: 18),
            label: const Text('Chụp'),
            onPressed: () => _addImage(context, ImageSource.camera),
          ),
          ActionChip(
            avatar: const Icon(Icons.attach_file_rounded, size: 18),
            label: const Text('Tệp'),
            onPressed: () => _addFile(context),
          ),
          ActionChip(
            avatar: const Icon(Icons.mic_rounded, size: 18),
            label: const Text('Ghi âm'),
            onPressed: () => _record(context),
          ),
        ])
      else
        Text('Đã đủ $maxAttachmentsPerTask tệp cho việc này.', style: context.text.bodySmall),
    ]);
  }

  Future<void> _add(BuildContext context, List<int> bytes, String name, AttachKind kind) async {
    final messenger = ScaffoldMessenger.of(context);
    if (bytes.length > maxAttachmentBytes) {
      showMessage(messenger, 'Tệp lớn hơn ${formatBytes(maxAttachmentBytes)}, chưa đính kèm được.', error: true);
      return;
    }
    if (taskId == null) {
      onDrafts([...drafts, AttachmentDraft(bytes: bytes, name: name, kind: kind)]);
      return;
    }
    try {
      await context.read<AppState>().addAttachment(taskId!, bytes, name: name, kind: kind);
    } catch (e) {
      showMessage(messenger, e is StateError ? e.message : friendlyError('đính kèm tệp', e), error: true);
    }
  }

  Future<void> _addImage(BuildContext context, ImageSource source) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
      if (x == null || !context.mounted) return;
      final bytes = await x.readAsBytes();
      if (!context.mounted) return;
      final name = x.name.contains('.') ? x.name : '${x.name}.jpg';
      await _add(context, bytes, name, AttachKind.image);
    } catch (e) {
      showMessage(
          messenger,
          source == ImageSource.camera
              ? 'Chưa mở được máy ảnh. Kiểm tra quyền máy ảnh trong Cài đặt của điện thoại.'
              : 'Chưa thêm được ảnh. Thử lại nhé.',
          error: true);
    }
  }

  Future<void> _addFile(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final f = await FilePicker.pickFile(dialogTitle: 'Chọn tệp đính kèm');
      if (f == null || !context.mounted) return;
      final len = await f.length();
      if (len != null && len > maxAttachmentBytes) {
        showMessage(messenger, 'Tệp lớn hơn ${formatBytes(maxAttachmentBytes)}, chưa đính kèm được.', error: true);
        return;
      }
      final bytes = await f.readAsBytes();
      if (!context.mounted) return;
      await _add(context, bytes, f.name, guessKind(f.name));
    } catch (e) {
      showMessage(messenger, friendlyError('mở tệp', e), error: true);
    }
  }

  Future<void> _record(BuildContext context) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final bridge = PlatformBridge.instance;
    if (!await bridge.requestPermission('mic')) {
      showMessage(messenger, 'Cần quyền micro để ghi âm. Bạn bật trong Cài đặt của điện thoại nhé.', error: true);
      return;
    }
    final path = await state.newRecordingPath();
    if (!context.mounted) return;
    final ms = await showModalBottomSheet<int>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => RecordSheet(path: path),
    );
    if (ms == null) return;
    if (taskId == null) {
      String two(int n) => n.toString().padLeft(2, '0');
      final t = DateTime.now();
      onDrafts([
        ...drafts,
        AttachmentDraft(path: path, name: 'Ghi âm ${two(t.hour)}:${two(t.minute)}', kind: AttachKind.audio, durationMs: ms),
      ]);
      return;
    }
    try {
      await state.addRecording(taskId!, path, ms);
    } catch (e) {
      showMessage(messenger, e is StateError ? e.message : friendlyError('lưu bản ghi âm', e), error: true);
    }
  }
}

/// Bảng đang ghi âm: đồng hồ, nút Huỷ và Xong. Trả về thời lượng (ms), null nếu huỷ.
class RecordSheet extends StatefulWidget {
  const RecordSheet({super.key, required this.path});
  final String path;

  @override
  State<RecordSheet> createState() => _RecordSheetState();
}

class _RecordSheetState extends State<RecordSheet> {
  final _bridge = PlatformBridge.instance;
  Timer? _timer;
  int _ms = 0;
  bool _started = false;
  bool _failed = false;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final ok = await _bridge.audioStart(widget.path);
    if (!mounted) {
      if (ok) await _bridge.audioCancel();
      return;
    }
    setState(() {
      _started = ok;
      _failed = !ok;
    });
    if (ok) {
      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) async {
        final ms = await _bridge.audioElapsed();
        if (mounted) setState(() => _ms = ms);
        if (ms >= 10 * 60 * 1000) _finish(); // Tối đa 10 phút.
      });
    }
  }

  Future<void> _finish() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    final ms = await _bridge.audioStop();
    if (!mounted) return;
    if (ms == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bản ghi quá ngắn hoặc bị lỗi, chưa lưu.')));
    }
    Navigator.pop(context, ms);
  }

  Future<void> _cancel() async {
    if (_closing) return;
    _closing = true;
    _timer?.cancel();
    await _bridge.audioCancel();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_closing) unawaited(_bridge.audioCancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.lg, Gap.page, Gap.lg),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(_failed ? Icons.mic_off_rounded : Icons.mic_rounded, size: 48, color: _failed ? colors.error : colors.primary),
          const SizedBox(height: Gap.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              _failed ? 'Không mở được micro' : (_started ? 'Đang ghi âm ${formatClip(_ms)}' : 'Đang mở micro…'),
              style: context.text.titleLarge,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: Gap.xs),
          Text(
            _failed ? 'Có thể app khác đang dùng micro. Thử lại sau nhé.' : 'Tối đa 10 phút. Bản ghi chỉ lưu trên máy.',
            style: context.text.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: Gap.lg),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _cancel, child: Text(_failed ? 'Đóng' : 'Huỷ'))),
            const SizedBox(width: Gap.md),
            Expanded(
              child: FilledButton.icon(
                onPressed: _started ? _finish : null,
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Xong'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

IconData attachIcon(AttachKind k, String ext) => switch (k) {
      AttachKind.image => Icons.image_rounded,
      AttachKind.audio => Icons.graphic_eq_rounded,
      AttachKind.file => switch (ext) {
          'pdf' => Icons.picture_as_pdf_rounded,
          'doc' || 'docx' || 'txt' || 'md' => Icons.description_rounded,
          'xls' || 'xlsx' || 'csv' => Icons.table_chart_rounded,
          'zip' || 'rar' || '7z' => Icons.folder_zip_rounded,
          _ => Icons.insert_drive_file_rounded,
        },
    };

class _SavedTile extends StatelessWidget {
  const _SavedTile({required this.a});
  final TaskAttachment a;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final path = state.attachmentPath(a);
    final sub = a.kind == AttachKind.audio && a.durationMs > 0 ? formatClip(a.durationMs) : formatBytes(a.size);
    return _Row(
      leading: a.kind == AttachKind.image
          ? ClipRRect(
              borderRadius: BorderRadius.circular(Radii.sm),
              child: Image.file(
                File(path),
                width: 44,
                height: 44,
                fit: BoxFit.cover,
                cacheWidth: 132,
                errorBuilder: (_, _, _) => const SizedBox(width: 44, height: 44, child: Icon(Icons.broken_image_outlined)),
              ),
            )
          : a.kind == AttachKind.audio
              ? AudioPlayButton(path: path, label: a.name)
              : SizedBox(width: 44, height: 44, child: Icon(attachIcon(a.kind, a.ext))),
      title: a.name,
      subtitle: sub,
      onTap: a.kind == AttachKind.audio ? null : () => openAttachment(context, a),
      trailing: PopupMenuButton<String>(
        tooltip: 'Thao tác với "${a.name}"',
        onSelected: (v) async {
          final messenger = ScaffoldMessenger.of(context);
          if (v == 'share') {
            if (!await PlatformBridge.instance.shareFile(path, name: a.name.contains('.') ? a.name : '${a.name}.${a.ext}')) {
              showMessage(messenger, 'Máy này chưa chia sẻ được tệp.', error: true);
            }
          } else if (v == 'rename') {
            if (!context.mounted) return;
            final name = await _askName(context, a.name);
            if (name != null) await state.renameAttachment(a.id, name);
          } else if (v == 'delete') {
            if (!context.mounted) return;
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Gỡ tệp đính kèm?'),
                content: Text('"${a.name}" sẽ bị xoá khỏi việc và khỏi máy.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Giữ lại')),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Gỡ tệp')),
                ],
              ),
            );
            if (ok == true) {
              await PlatformBridge.instance.playStop();
              await state.removeAttachment(a.id);
              showMessage(messenger, 'Đã gỡ tệp.');
            }
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'share', child: Text('Chia sẻ')),
          PopupMenuItem(value: 'rename', child: Text('Đổi tên')),
          PopupMenuItem(value: 'delete', child: Text('Gỡ tệp')),
        ],
      ),
    );
  }
}

Future<String?> _askName(BuildContext context, String current) {
  final c = TextEditingController(text: current);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Đổi tên tệp'),
      content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(labelText: 'Tên')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim().isEmpty ? null : c.text.trim()), child: const Text('Lưu')),
      ],
    ),
  );
}

/// Mở tệp đính kèm: ảnh xem trong app, ghi âm phát trong app, tệp khác mở bằng app trên máy.
Future<void> openAttachment(BuildContext context, TaskAttachment a) async {
  final state = context.read<AppState>();
  final path = state.attachmentPath(a);
  if (a.kind == AttachKind.image) {
    await Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(a.name)),
        body: Center(
          child: InteractiveViewer(maxScale: 5, child: Image.file(File(path), semanticLabel: a.name)),
        ),
      ),
    ));
    return;
  }
  if (a.kind == AttachKind.audio) {
    final b = PlatformBridge.instance;
    final s = await b.playState();
    if (s.playing && s.path == path) {
      await b.playStop();
    } else {
      await b.playStart(path);
    }
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  final name = a.name.contains('.') ? a.name : '${a.name}.${a.ext}';
  if (!await PlatformBridge.instance.viewFile(path, name: name)) {
    showMessage(messenger, 'Chưa có app nào trên máy mở được tệp này.', error: true);
  }
}

class _DraftTile extends StatelessWidget {
  const _DraftTile({required this.d, required this.onRemove});
  final AttachmentDraft d;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => _Row(
        leading: d.kind == AttachKind.image && d.bytes != null
            ? ClipRRect(
                borderRadius: BorderRadius.circular(Radii.sm),
                child: Image.memory(
                  d.bytes is Uint8List ? d.bytes as Uint8List : Uint8List.fromList(d.bytes!),
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  cacheWidth: 132,
                  errorBuilder: (_, _, _) => const SizedBox(width: 44, height: 44, child: Icon(Icons.image_rounded)),
                ),
              )
            : SizedBox(width: 44, height: 44, child: Icon(attachIcon(d.kind, extOf(d.name)))),
        title: d.name,
        subtitle: d.kind == AttachKind.audio ? '${formatClip(d.durationMs)} · lưu cùng việc' : '${formatBytes(d.size)} · lưu cùng việc',
        trailing: IconButton(tooltip: 'Bỏ "${d.name}"', icon: const Icon(Icons.close_rounded), onPressed: onRemove),
      );
}

class _Row extends StatelessWidget {
  const _Row({required this.leading, required this.title, required this.subtitle, this.onTap, this.trailing});
  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.xs),
          child: Row(children: [
            leading,
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodyMedium),
                Text(subtitle, style: context.text.bodySmall),
              ]),
            ),
            ?trailing,
          ]),
        ),
      );
}

/// Nút phát / dừng một bản ghi âm, có vòng tiến độ.
class AudioPlayButton extends StatefulWidget {
  const AudioPlayButton({super.key, required this.path, required this.label});
  final String path;
  final String label;

  @override
  State<AudioPlayButton> createState() => _AudioPlayButtonState();
}

class _AudioPlayButtonState extends State<AudioPlayButton> {
  final _b = PlatformBridge.instance;
  Timer? _poll;
  bool _playing = false;
  double _progress = 0;

  Future<void> _toggle() async {
    if (_playing) {
      await _b.playStop();
      _stopPolling();
      return;
    }
    if (!await _b.playStart(widget.path)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Không phát được bản ghi này.')));
      }
      return;
    }
    setState(() => _playing = true);
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      final s = await _b.playState();
      if (!mounted) return;
      if (!s.playing || s.path != widget.path) {
        _stopPolling();
      } else {
        setState(() => _progress = s.dur <= 0 ? 0 : (s.pos / s.dur).clamp(0, 1));
      }
    });
  }

  void _stopPolling() {
    _poll?.cancel();
    if (mounted) {
      setState(() {
        _playing = false;
        _progress = 0;
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    if (_playing) unawaited(_b.playStop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 44,
        height: 44,
        child: Stack(alignment: Alignment.center, children: [
          if (_playing) CircularProgressIndicator(value: _progress, strokeWidth: 3),
          IconButton(
            tooltip: _playing ? 'Dừng "${widget.label}"' : 'Phát "${widget.label}"',
            icon: Icon(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded),
            onPressed: _toggle,
          ),
        ]),
      );
}
