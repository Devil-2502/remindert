import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/ics_export.dart';
import '../data/pdf_export.dart';
import '../data/platform_bridge.dart';
import '../ui/theme.dart';
import 'feedback.dart';

enum ExportFormat { pdf, ics }

/// Nội dung tệp xuất (tách ra để kiểm thử).
Future<(Uint8List, String, String)> buildExport(AppState state, ExportFormat f, ExportRange r,
    {pw.Font? regular, pw.Font? bold}) async {
  final now = state.now;
  final tasks = tasksInRange(state.tasks, r, now);
  String two(int n) => n.toString().padLeft(2, '0');
  final stamp = '${now.year}${two(now.month)}${two(now.day)}';
  if (f == ExportFormat.ics) {
    final ics = buildIcs(tasks, now: now, subtasks: state.subtasks);
    return (Uint8List.fromList(utf8.encode(ics)), 'ReminderT_lich_$stamp.ics', 'text/calendar');
  }
  final reg = regular ?? pw.Font.ttf(await rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf'));
  final bo = bold ?? pw.Font.ttf(await rootBundle.load('assets/fonts/BeVietnamPro-SemiBold.ttf'));
  final bytes = await buildPlanPdf(
      tasks: tasks, rangeLabel: exportRangeLabels[r]!, now: now, regular: reg, bold: bo, subtasks: state.subtasks);
  return (bytes, 'ReminderT_ke_hoach_$stamp.pdf', 'application/pdf');
}

/// 5.4: xuất kế hoạch ra PDF (in, gửi) hoặc .ics (nhập vào lịch khác).
Future<void> showExportSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const ExportSheet(),
    );

class ExportSheet extends StatefulWidget {
  const ExportSheet({super.key});

  @override
  State<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<ExportSheet> {
  ExportFormat _format = ExportFormat.pdf;
  ExportRange _range = ExportRange.week;
  bool _busy = false;

  Future<void> _run({required bool share}) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final (bytes, name, mime) = await buildExport(state, _format, _range);
      if (share) {
        final dir = Directory(p.join(p.dirname(state.imagesDir), 'exports'));
        await dir.create(recursive: true);
        final f = File(p.join(dir.path, name));
        await f.writeAsBytes(bytes, flush: true);
        final ok = await PlatformBridge.instance.shareFile(f.path, name: name, mime: mime);
        if (!ok) {
          showMessage(messenger, 'Máy này chưa chia sẻ được tệp. Thử "Lưu vào máy" nhé.', error: true);
          return;
        }
      } else {
        final uri = await FilePicker.saveFile(dialogTitle: 'Lưu tệp', fileName: name, mimeType: mime, bytes: bytes);
        if (uri == null) {
          showMessage(messenger, 'Chưa lưu vì bạn đã đóng hộp chọn nơi lưu.');
          return;
        }
        showMessage(messenger, _format == ExportFormat.pdf ? 'Đã lưu PDF.' : 'Đã lưu tệp lịch .ics.');
      }
      nav.pop();
    } catch (e) {
      showMessage(messenger, friendlyError('xuất tệp', e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final count = tasksInRange(state.tasks, _range, state.now).length;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Xuất kế hoạch', style: context.text.titleLarge),
          const SizedBox(height: Gap.md),
          Text('Định dạng', style: context.text.titleSmall),
          const SizedBox(height: Gap.xs),
          Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
            ChoiceChip(
              avatar: const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: const Text('PDF để in, gửi'),
              selected: _format == ExportFormat.pdf,
              onSelected: (_) => setState(() => _format = ExportFormat.pdf),
            ),
            ChoiceChip(
              avatar: const Icon(Icons.event_rounded, size: 18),
              label: const Text('Lịch .ics'),
              selected: _format == ExportFormat.ics,
              onSelected: (_) => setState(() => _format = ExportFormat.ics),
            ),
          ]),
          const SizedBox(height: Gap.xs),
          Text(
            _format == ExportFormat.pdf
                ? 'Danh sách việc theo ngày, có ô để tích tay.'
                : 'Nhập vào Google Calendar, Outlook… Việc có giờ thành sự kiện (giữ lịch lặp), việc không giờ thành việc cần làm.',
            style: context.text.bodySmall?.copyWith(color: context.status.subtle),
          ),
          const SizedBox(height: Gap.md),
          Text('Phạm vi', style: context.text.titleSmall),
          const SizedBox(height: Gap.xs),
          Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
            for (final r in ExportRange.values)
              ChoiceChip(label: Text(exportRangeLabels[r]!), selected: _range == r, onSelected: (_) => setState(() => _range = r)),
          ]),
          const SizedBox(height: Gap.xs),
          Text(count == 0 ? 'Không có việc nào trong phạm vi này.' : '$count việc chưa xong (gồm việc quá hạn).',
              style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
          const SizedBox(height: Gap.lg),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : () => _run(share: false),
                icon: const Icon(Icons.save_alt_rounded),
                label: const Text('Lưu vào máy'),
              ),
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : () => _run(share: true),
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Icon(Icons.share_rounded),
                label: const Text('Chia sẻ'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
