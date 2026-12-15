import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/planner_extra.dart';
import '../ui/icons.dart';
import 'pick_color.dart';
import '../ui/theme.dart';
import 'format.dart';

/// Tên của "danh sách" mặc định (việc chưa thuộc danh sách nào).
const inboxName = 'Hộp thư chung';

TaskList? listOf(BuildContext context, int? id) => context.read<AppState>().listById(id);

/// Chấm màu + tên danh sách (dùng trên thẻ việc).
class ListLabel extends StatelessWidget {
  const ListLabel(this.list, {super.key});
  final TaskList list;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(iconNamed(list.icon), size: 16, color: Color(list.color)),
      const SizedBox(width: 4),
      Flexible(
        child: Text(list.name,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
      ),
    ]);
  }
}

/// Chọn danh sách. Trả về id, 0 = Hộp thư chung, null = huỷ.
Future<int?> pickList(BuildContext context, int? current) {
  final state = context.read<AppState>();
  return showModalBottomSheet<int>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: Gap.lg), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
          child: Text('Chọn danh sách', style: Theme.of(ctx).textTheme.titleLarge),
        ),
        ListTile(
          leading: const Icon(Icons.inbox_rounded),
          title: const Text(inboxName),
          selected: current == null,
          trailing: current == null ? const Icon(Icons.check_rounded) : null,
          onTap: () => Navigator.pop(ctx, 0),
        ),
        for (final l in state.activeLists)
          ListTile(
            leading: Icon(iconNamed(l.icon), color: Color(l.color)),
            title: Text(l.name),
            subtitle: l.description.isEmpty ? null : Text(l.description, maxLines: 1, overflow: TextOverflow.ellipsis),
            selected: current == l.id,
            trailing: current == l.id ? const Icon(Icons.check_rounded) : null,
            onTap: () => Navigator.pop(ctx, l.id),
          ),
        ListTile(
          leading: const Icon(Icons.add_rounded),
          title: const Text('Tạo danh sách mới…'),
          onTap: () async {
            final created = await editList(ctx, null);
            if (created != null && ctx.mounted) Navigator.pop(ctx, created.id);
          },
        ),
      ]),
    ),
  );
}

/// Màu cho danh sách (đủ tương phản khi dùng làm biểu tượng trên nền sáng / tối).
const listColors = <int>[0xFF7C6FE6, 0xFF13987A, 0xFFD8643C, 0xFFC2417A, 0xFF2457C5, 0xFF8A6FE8, 0xFF9A7B1C];

/// Tạo / sửa danh sách: tên, biểu tượng, màu, mô tả. Trả về bản đã lưu.
Future<TaskList?> editList(BuildContext context, TaskList? list) {
  return showModalBottomSheet<TaskList>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => _ListEditor(list: list),
  );
}

class _ListEditor extends StatefulWidget {
  const _ListEditor({this.list});
  final TaskList? list;
  @override
  State<_ListEditor> createState() => _ListEditorState();
}

class _ListEditorState extends State<_ListEditor> {
  late final _name = TextEditingController(text: widget.list?.name ?? '');
  late final _desc = TextEditingController(text: widget.list?.description ?? '');
  late String _icon = widget.list?.icon ?? 'list';
  late int _color = widget.list?.color ?? listColors.first;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Hãy đặt tên cho danh sách');
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    final state = context.read<AppState>();
    final nav = Navigator.of(context);
    try {
      final base = widget.list ?? TaskList(name: name, createdAt: state.now);
      final saved = await state.saveList(base.copyWith(name: name, icon: _icon, color: _color, description: _desc.text.trim()));
      nav.pop(saved);
    } catch (e) {
      setState(() {
        _saving = false;
        _error = 'Chưa lưu được danh sách. Thử lại nhé.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.list == null ? 'Danh sách mới' : 'Sửa danh sách', style: context.text.titleLarge),
          const SizedBox(height: Gap.md),
          if (widget.list == null && context.read<AppState>().lists.isEmpty)
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              for (final (name, icon, color) in suggestedLists)
                ActionChip(
                  avatar: Icon(iconNamed(icon), size: 18, color: Color(color)),
                  label: Text(name),
                  onPressed: () => setState(() {
                    _name.text = name;
                    _icon = icon;
                    _color = listColors[suggestedLists.indexWhere((e) => e.$1 == name) % listColors.length];
                  }),
                ),
            ]),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _name,
            autofocus: widget.list == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Tên danh sách', errorText: _error),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _desc,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Mô tả (không bắt buộc)'),
          ),
          const SizedBox(height: Gap.lg),
          Text('Biểu tượng', style: context.text.titleSmall),
          const SizedBox(height: Gap.sm),
          Wrap(spacing: Gap.xs, runSpacing: Gap.xs, children: [
            for (final e in namedIcons.entries)
              IconButton.filledTonal(
                tooltip: 'Biểu tượng ${e.key}',
                isSelected: _icon == e.key,
                style: IconButton.styleFrom(
                  backgroundColor: _icon == e.key ? Color(_color).withValues(alpha: .22) : null,
                  foregroundColor: _icon == e.key ? Color(_color) : null,
                ),
                onPressed: () => setState(() => _icon = e.key),
                icon: Icon(e.value),
              ),
          ]),
          const SizedBox(height: Gap.lg),
          Text('Màu', style: context.text.titleSmall),
          const SizedBox(height: Gap.sm),
          Wrap(spacing: Gap.xs, runSpacing: Gap.xs, children: [
            for (final (i, c) in listColors.indexed)
              Semantics(
                label: 'Màu ${i + 1}',
                selected: _color == c,
                button: true,
                child: InkResponse(
                  onTap: () => setState(() => _color = c),
                  radius: 26,
                  child: SizedBox.square(
                    dimension: 48,
                    child: Center(
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Color(c),
                        child: _color == c ? const Icon(Icons.check_rounded, color: Colors.white, size: 18) : null,
                      ),
                    ),
                  ),
                ),
              ),
            // 5.4: màu bất kỳ.
            Semantics(
              label: 'Chọn màu khác',
              selected: !listColors.contains(_color),
              button: true,
              child: InkResponse(
                onTap: () async {
                  final c = await pickColor(context, initial: Color(_color), title: 'Màu danh sách');
                  if (c != null) setState(() => _color = c.toARGB32());
                },
                radius: 26,
                child: SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: listColors.contains(_color) ? context.colors.surfaceContainerHighest : Color(_color),
                      child: Icon(
                        listColors.contains(_color) ? Icons.palette_rounded : Icons.check_rounded,
                        color: listColors.contains(_color) ? context.colors.onSurfaceVariant : Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
          const SizedBox(height: Gap.xl),
          FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Đang lưu…' : 'Lưu')),
        ]),
      ),
    );
  }
}

/// "Trước 1 ngày, trước 30 phút và đúng giờ".
String describeReminders(List<int> offsets, {bool block = false}) {
  final sorted = {...offsets}.toList()..sort((a, b) => b.compareTo(a));
  final parts = [
    for (final m in sorted) m == 0 ? (block ? 'đúng giờ bắt đầu' : 'đúng giờ hạn') : 'trước ${reminderOffsetLabel(m)}',
  ];
  if (parts.isEmpty) return 'Không nhắc';
  final text = parts.length == 1 ? parts.first : '${parts.sublist(0, parts.length - 1).join(', ')} và ${parts.last}';
  return text[0].toUpperCase() + text.substring(1);
}

/// Chọn nhiều mốc nhắc (tối đa 4). Trả về danh sách phút trước, hoặc null nếu huỷ.
Future<List<int>?> pickReminders(BuildContext context,
    {required List<int> current, required DateTime? start, bool block = false}) {
  final picked = {...current};
  return showModalBottomSheet<List<int>>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final full = picked.length >= maxExtraReminders + 1;
        return SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: Gap.lg), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xs),
              child: Text('Mốc nhắc', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
              child: Text(
                'Chọn tối đa 4 mốc. Hoãn chỉ dời lời nhắc đang hiện; các mốc sau vẫn giữ. '
                'Việc lặp: mỗi lần lặp có đủ các mốc này.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ),
            for (final m in reminderOffsetChoices)
              CheckboxListTile(
                value: picked.contains(m),
                title: Text(m == 0 ? (block ? 'Đúng giờ bắt đầu' : 'Đúng giờ hạn') : 'Trước ${reminderOffsetLabel(m)}'),
                subtitle: start == null ? null : Text('Lúc ${formatDue(start.subtract(Duration(minutes: m)))}'),
                onChanged: !picked.contains(m) && full
                    ? null
                    : (v) => setSheet(() => v == true ? picked.add(m) : picked.remove(m)),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.md, Gap.xl, 0),
              child: FilledButton(
                onPressed: picked.isEmpty ? null : () => Navigator.pop(ctx, picked.toList()),
                child: Text(picked.isEmpty ? 'Chọn ít nhất một mốc' : 'Xong (${picked.length} mốc)'),
              ),
            ),
          ]),
        );
      },
    ),
  );
}
