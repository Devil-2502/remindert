import 'dart:io';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../data/crash_log.dart';
import '../data/platform_bridge.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';

/// 5.5: Nhật ký lỗi. Xem, gửi báo lỗi (bảng Chia sẻ), sao chép hoặc xoá.
class CrashScreen extends StatefulWidget {
  const CrashScreen({super.key, this.log});
  final CrashLog? log;

  @override
  State<CrashScreen> createState() => _CrashScreenState();
}

class _CrashScreenState extends State<CrashScreen> {
  CrashLog get _log => widget.log ?? CrashLog.instance;
  late Future<List<CrashEntry>> _entries = _log.read();

  Future<String> _report(List<CrashEntry> list) async {
    final d = await PlatformBridge.instance.diagnostics();
    final device = d == null ? '' : '${d.manufacturer} ${d.model}, Android SDK ${d.sdk}';
    return CrashLog.report(list, device: device);
  }

  Future<void> _send(List<CrashEntry> list) async {
    final messenger = ScaffoldMessenger.of(context);
    final text = await _report(list);
    try {
      final f = File('${Directory.systemTemp.path}/ReminderT_bao_loi.txt');
      await f.writeAsString(text, flush: true);
      final ok = await PlatformBridge.instance.shareFile(f.path,
          name: 'ReminderT_bao_loi.txt', mime: 'text/plain', text: 'Báo lỗi ReminderT (${list.length} lỗi)');
      if (!ok) {
        await Clipboard.setData(ClipboardData(text: text));
        showMessage(messenger, 'Máy chưa mở được bảng Chia sẻ, đã chép báo lỗi để bạn dán vào email.');
      }
    } catch (e) {
      showMessage(messenger, friendlyError('gửi báo lỗi', e), error: true);
    }
  }

  Future<void> _copy(List<CrashEntry> list) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: await _report(list)));
    showMessage(messenger, 'Đã chép nội dung báo lỗi.');
  }

  Future<void> _clear() async {
    await _log.clear();
    if (mounted) setState(() => _entries = _log.read());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nhật ký lỗi')),
      body: FutureBuilder<List<CrashEntry>>(
        future: _entries,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Không đọc được nhật ký lỗi: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return const StateView(
              kind: StateKind.success,
              icon: Icons.verified_rounded,
              title: 'Chưa ghi nhận lỗi nào',
              message: 'Khi app gặp lỗi, chi tiết được lưu ở đây để bạn gửi cho nhà phát triển nếu muốn.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                'Nhật ký chỉ nằm trong máy bạn, app không tự gửi đi. Nội dung gồm phiên bản app, đời máy và chi tiết kỹ thuật '
                'của lỗi, không có việc hay ghi chú của bạn.',
                style: context.text.bodyMedium,
              ),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                  onPressed: () => _send(list),
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('Gửi báo lỗi'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _copy(list),
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('Sao chép'),
                ),
                TextButton.icon(
                  onPressed: _clear,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Xoá nhật ký'),
                ),
              ]),
              const SizedBox(height: 12),
              for (final e in list)
                Card(
                  child: ExpansionTile(
                    leading: Icon(e.fatal ? Icons.error_rounded : Icons.warning_amber_rounded,
                        color: e.fatal ? Theme.of(context).colorScheme.error : null),
                    title: Text(e.sourceLabel),
                    subtitle: Text('${formatDateTimeFull(e.at)} · ${e.version}\n${e.title}', maxLines: 3, overflow: TextOverflow.ellipsis),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    children: [
                      SelectableText(
                        '${e.message}\n\n${e.stack}'.trim(),
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> openCrashScreen(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const CrashScreen()));
