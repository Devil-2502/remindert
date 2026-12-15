import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/task_import.dart';
import '../ui/theme.dart';
import 'feedback.dart';
import 'format.dart';

/// 5.5: chọn cách nhập việc từ nơi khác.
Future<void> showImportSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Nhập việc từ nơi khác', style: Theme.of(sheet).textTheme.titleLarge),
            ),
            ListTile(
              leading: const Icon(Icons.upload_file_rounded),
              title: const Text('Chọn tệp'),
              subtitle: const Text('Lịch .ics (Google Calendar, Outlook), Tasks.json của Google Tasks, '
                  'CSV của Todoist hoặc của ReminderT'),
              onTap: () {
                Navigator.pop(sheet);
                importFromFile(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.notes_rounded),
              title: const Text('Dán danh sách chữ'),
              subtitle: const Text('Mỗi dòng một việc. Viết giờ như ô Thêm nhanh: "mai 9h nộp báo cáo"'),
              onTap: () {
                Navigator.pop(sheet);
                importFromText(context);
              },
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Cách lấy tệp: Google Calendar trên máy tính > Cài đặt > Nhập và xuất > Xuất. '
                'Google Tasks: takeout.google.com, chọn Tasks. Todoist: mở dự án > ⋯ > Xuất dưới dạng tệp CSV.',
              ),
            ),
          ]),
        ),
      ),
    );

Future<void> importFromFile(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final files = await FilePicker.pickFiles(dialogTitle: 'Chọn tệp để nhập việc');
    if (files.isEmpty || !context.mounted) return;
    final f = files.first;
    final bytes = await f.readAsBytes();
    if (!context.mounted) return;
    await openImportPreview(context, utf8.decode(bytes, allowMalformed: true), name: f.name);
  } catch (e) {
    showMessage(messenger, friendlyError('mở tệp', e), error: true);
  }
}

Future<void> importFromText(BuildContext context) async {
  final ctl = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Dán danh sách việc'),
      content: TextField(
        controller: ctl,
        autofocus: true,
        minLines: 6,
        maxLines: 12,
        decoration: const InputDecoration(hintText: '- Mua sữa\n- Mai 9h họp nhóm\n- Thứ 6 nộp báo cáo !!'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Huỷ')),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('Xem trước')),
      ],
    ),
  );
  if (text == null || text.trim().isEmpty || !context.mounted) return;
  await openImportPreview(context, text, name: '', forceText: true);
}

/// Đọc nội dung rồi mở màn xem trước. Báo lỗi dễ hiểu nếu không đọc được.
Future<void> openImportPreview(BuildContext context, String text, {String name = '', bool forceText = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  final ImportResult r;
  try {
    final now = context.read<AppState>().now;
    r = forceText ? parseTextList(text, now: now) : parseImport(text, name: name, now: now);
  } on ImportFormatException catch (e) {
    showMessage(messenger, e.message, error: true);
    return;
  } catch (e) {
    showMessage(messenger, 'Không đọc được tệp này. Hãy chọn tệp .ics, .json hoặc .csv.', error: true);
    return;
  }
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ImportPreviewScreen(result: r)));
}

class ImportPreviewScreen extends StatefulWidget {
  const ImportPreviewScreen({super.key, required this.result});
  final ImportResult result;

  @override
  State<ImportPreviewScreen> createState() => _ImportPreviewScreenState();
}

class _ImportPreviewScreenState extends State<ImportPreviewScreen> {
  late final List<bool> _picked = [for (final d in widget.result.drafts) d.suggested];
  bool _busy = false;

  int get _count => _picked.where((x) => x).length;

  Future<void> _add() async {
    setState(() => _busy = true);
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final now = state.now;
      final drafts = [
        for (var i = 0; i < widget.result.drafts.length; i++)
          if (_picked[i]) widget.result.drafts[i].toTask(now)
      ];
      final r = await state.createPlanTasks(drafts);
      nav.pop();
      showMessage(
        messenger,
        'Đã thêm ${r.changed} việc.${r.reminderFailed > 0 ? ' ${r.reminderFailed} việc chưa đặt được lời nhắc, kiểm tra quyền thông báo.' : ''}',
        error: r.reminderFailed > 0,
      );
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      showMessage(messenger, friendlyError('thêm việc', e), error: true);
    }
  }

  String _when(ImportDraft d) {
    if (d.start == null) return 'Không có hạn';
    final s = d.start!;
    final day = formatDateTimeFull(s);
    final parts = [
      d.durationMin > 0 ? '$day, ${formatDuration(d.durationMin)}' : day,
      if (d.rule.repeats) d.rule.describe(d.dueAt!),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.result;
    final scheme = Theme.of(context).colorScheme;
    final all = _count == r.drafts.length;
    return Scaffold(
      appBar: AppBar(
        title: Text('Nhập từ ${importSourceLabels[r.source]}'),
        actions: [
          IconButton(
            tooltip: all ? 'Bỏ chọn hết' : 'Chọn hết',
            onPressed: () => setState(() => _picked.fillRange(0, _picked.length, !all)),
            icon: Icon(all ? Icons.deselect_rounded : Icons.select_all_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Đọc được ${r.drafts.length} việc'
              '${r.skipped > 0 ? ', bỏ qua ${r.skipped} mục đã huỷ, đã xoá hoặc không có tên' : ''}. '
              'Việc đã xong và sự kiện đã qua được bỏ chọn sẵn.',
              style: context.text.bodyMedium,
            ),
          ),
          for (var i = 0; i < r.drafts.length; i++)
            CheckboxListTile(
              value: _picked[i],
              onChanged: _busy ? null : (v) => setState(() => _picked[i] = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                r.drafts[i].title,
                style: r.drafts[i].done ? const TextStyle(decoration: TextDecoration.lineThrough) : null,
              ),
              subtitle: Text([
                _when(r.drafts[i]),
                if (r.drafts[i].priority == Priority.high) 'Ưu tiên cao',
                if (r.drafts[i].tag.isNotEmpty) '#${r.drafts[i].tag}',
                if (r.drafts[i].done) 'Đã xong',
                if (r.drafts[i].warning != null) r.drafts[i].warning!,
              ].join('\n')),
              isThreeLine: r.drafts[i].warning != null,
              secondary: r.drafts[i].warning != null ? Icon(Icons.info_outline_rounded, color: scheme.tertiary) : null,
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _busy || _count == 0 ? null : _add,
            icon: const Icon(Icons.playlist_add_rounded),
            label: Text(_busy ? 'Đang thêm…' : 'Thêm $_count việc'),
          ),
        ),
      ),
    );
  }
}
