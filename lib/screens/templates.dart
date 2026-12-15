import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/planner_models.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'feedback.dart';
import 'format.dart';

/// Bảng chọn mẫu việc. Mẫu do người dùng lưu có nút xoá.
Future<TaskTemplate?> pickTemplate(BuildContext context, List<TaskTemplate> templates) {
  return showModalBottomSheet<TaskTemplate>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => _TemplateSheet(initial: templates),
  );
}

class _TemplateSheet extends StatelessWidget {
  const _TemplateSheet({required this.initial});
  final List<TaskTemplate> initial;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final list = state.templates;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.only(bottom: Gap.xl),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xs),
            child: Text('Chọn mẫu', style: context.text.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
            child: Text('Mẫu điền sẵn tên, checklist và lời nhắc. Bạn vẫn sửa được trước khi lưu.',
                style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
          ),
          for (final t in list)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: context.colors.primaryContainer,
                foregroundColor: context.colors.onPrimaryContainer,
                child: Icon(iconNamed(t.icon)),
              ),
              title: Text(t.name),
              subtitle: Text(
                [
                  if (t.checklist.isNotEmpty) '${t.checklist.length} mục checklist',
                  if (t.durationMin > 0) formatDuration(t.durationMin),
                  if (t.builtIn) 'Có sẵn',
                ].join(' · '),
              ),
              trailing: t.builtIn
                  ? null
                  : IconButton(
                      tooltip: 'Xoá mẫu "${t.name}"',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await state.deleteTemplate(t);
                        } catch (e) {
                          showMessage(messenger, friendlyError('xoá mẫu', e), error: true);
                        }
                      },
                    ),
              onTap: () => Navigator.pop(context, t),
            ),
        ],
      ),
    );
  }
}
