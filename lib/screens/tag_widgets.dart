import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../ui/theme.dart' show AppThemeX;

import '../app_state.dart';
import '../data/models.dart';

/// Nhãn nhỏ có chấm màu, dùng trong danh sách.
class TagLabel extends StatelessWidget {
  const TagLabel(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) {
    if (name.isEmpty) return const SizedBox.shrink();
    final color = context.select<AppState, int?>((s) => s.tagColor(name));
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.circle_rounded, size: 8, color: color == null ? Theme.of(context).colorScheme.outline : Color(color)),
      const SizedBox(width: 4),
      Flexible(
        child: Text(name,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall),
      ),
    ]);
  }
}

/// Chọn một nhãn từ danh sách, hoặc tạo nhãn mới có màu.
/// Nhấn giữ một nhãn để xoá nó (cũng xoá được trong Cài đặt > Nhãn).
class TagPicker extends StatelessWidget {
  const TagPicker({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Nhãn', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ChoiceChip(
              label: const Text('Không nhãn'),
              selected: value.isEmpty,
              onSelected: (_) => onChanged(''),
            ),
            for (final t in state.tagInfos)
              GestureDetector(
                onLongPress: () => _confirmDelete(context, t.name),
                child: ChoiceChip(
                  avatar: Icon(Icons.circle_rounded, size: 12, color: Color(t.color)),
                  label: Text(t.name),
                  selected: value == t.name,
                  onSelected: (_) => onChanged(t.name),
                ),
              ),
            ActionChip(
              avatar: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nhãn mới'),
              onPressed: () async {
                final name = await showNewTagDialog(context);
                if (name != null) onChanged(name);
              },
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmDelete(BuildContext context, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xoá nhãn "$name"?'),
        content: const Text('Các việc và ghi chú đang dùng nhãn này sẽ thành không nhãn.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<AppState>().deleteTag(name);
      if (value == name) onChanged('');
    }
  }
}

/// Hộp thoại tạo nhãn mới; trả về tên nhãn đã tạo.
Future<String?> showNewTagDialog(BuildContext context) async {
  final state = context.read<AppState>();
  final controller = TextEditingController();
  var color = tagPalette[state.tagInfos.length % tagPalette.length];
  final name = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('Nhãn mới'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Tên nhãn'),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in tagPalette)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setLocal(() => color = c),
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: Color(c),
                      child: c == color ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(
            onPressed: () {
              final n = controller.text.trim();
              if (n.isNotEmpty) Navigator.pop(ctx, n);
            },
            child: const Text('Tạo'),
          ),
        ],
      ),
    ),
  );
  if (name != null) await state.addTag(name, color);
  return name;
}

/// Chấm màu của nhãn.
class TagDot extends StatelessWidget {
  const TagDot(this.name, {super.key});
  final String name;

  @override
  Widget build(BuildContext context) {
    final color = context.select<AppState, int?>((s) => s.tagColor(name));
    return Icon(Icons.circle_rounded, size: 12, color: color == null ? Theme.of(context).colorScheme.outline : Color(color));
  }
}

/// Bảng chọn nhãn cho nhiều việc. Trả về tên nhãn ('' = bỏ nhãn) hoặc null.
Future<String?> showTagChooser(BuildContext context) {
  final state = context.read<AppState>();
  return showModalBottomSheet<String>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text('Gắn nhãn', style: Theme.of(ctx).textTheme.titleLarge),
        ),
        for (final t in state.tagInfos)
          ListTile(
            leading: Icon(Icons.circle_rounded, color: Color(t.color)),
            title: Text(t.name),
            onTap: () => Navigator.pop(ctx, t.name),
          ),
        ListTile(
          leading: const Icon(Icons.label_off_rounded),
          title: const Text('Bỏ nhãn'),
          onTap: () => Navigator.pop(ctx, ''),
        ),
        ListTile(
          leading: const Icon(Icons.add_rounded),
          title: const Text('Nhãn mới…'),
          onTap: () async {
            final name = await showNewTagDialog(ctx);
            if (name != null && ctx.mounted) Navigator.pop(ctx, name);
          },
        ),
      ]),
    ),
  );
}
