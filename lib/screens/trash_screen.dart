import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';

/// Thùng rác: việc đã xoá được giữ 30 ngày, lấy lại hoặc xoá hẳn.
class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final items = state.trash;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thùng rác'),
        actions: [
          if (items.isNotEmpty)
            TextButton(onPressed: () => _emptyAll(context, items.length), child: const Text('Dọn sạch')),
        ],
      ),
      body: SafeArea(
        top: false,
        child: items.isEmpty
            ? const Center(
                child: SingleChildScrollView(
                  child: StateView(
                    kind: StateKind.empty,
                    icon: Icons.delete_outline_rounded,
                    title: 'Thùng rác trống',
                    message: 'Việc bạn xoá sẽ nằm ở đây 30 ngày, lấy lại được cả checklist.',
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
                children: [
                  Text('Việc sẽ tự xoá hẳn sau 30 ngày.', style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
                  const SizedBox(height: Gap.sm),
                  for (final t in items) _TrashTile(task: t, now: state.now),
                ],
              ),
      ),
    );
  }

  Future<void> _emptyAll(BuildContext context, int n) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dọn sạch thùng rác?'),
        content: Text('$n việc sẽ bị xoá hẳn và không lấy lại được.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá hẳn')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final removed = await state.emptyTrash();
      showMessage(messenger, 'Đã xoá hẳn $removed việc.');
    } catch (e) {
      showMessage(messenger, friendlyError('dọn thùng rác', e), error: true);
    }
  }
}

class _TrashTile extends StatelessWidget {
  const _TrashTile({required this.task, required this.now});
  final Task task;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final deleted = task.deletedAt ?? now;
    final left = 30 - now.difference(deleted).inDays;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: Gap.xs),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.xs, Gap.sm),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(task.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
              const SizedBox(height: 2),
              Wrap(spacing: Gap.md, children: [
                MetaItem(icon: Icons.delete_outline_rounded, text: 'Xoá ${formatDue(deleted, now: now).toLowerCase()}'),
                MetaItem(icon: Icons.hourglass_bottom_rounded, text: left <= 1 ? 'Sắp xoá hẳn' : 'Còn $left ngày'),
              ]),
            ]),
          ),
          IconButton(
            tooltip: 'Lấy lại "${task.title}"',
            icon: const Icon(Icons.restore_rounded),
            onPressed: () async {
              final state = context.read<AppState>();
              final messenger = ScaffoldMessenger.of(context);
              try {
                final r = await state.restoreTask(task);
                final msg = r == null
                    ? null
                    : describeSchedule(r, state.permission, prefix: 'Đã lấy lại "${task.title}".');
                showMessage(messenger, msg?.text ?? 'Đã lấy lại "${task.title}".', error: msg?.error ?? false);
              } catch (e) {
                showMessage(messenger, friendlyError('lấy lại việc', e), error: true);
              }
            },
          ),
          IconButton(
            tooltip: 'Xoá hẳn "${task.title}"',
            icon: const Icon(Icons.delete_forever_rounded),
            onPressed: () async {
              final state = context.read<AppState>();
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Xoá hẳn việc này?'),
                  content: Text('"${task.title}" sẽ không lấy lại được.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá hẳn')),
                  ],
                ),
              );
              if (ok == true) await state.deleteForever(task);
            },
          ),
        ]),
      ),
    );
  }
}
