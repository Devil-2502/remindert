import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/planner_extra.dart';
import 'pick_color.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// Ảnh bìa có sẵn của sổ ghi chú: dải màu pastel (vẽ bằng mã, không cần tệp ảnh,
/// nên không làm phình bản sao lưu). Chỉ số 0 = không có ảnh bìa.
const notebookCovers = <(String, int, int)>[
  ('Không có', 0, 0),
  ('Oải hương', 0xFFE6DFFF, 0xFFCBBEFF),
  ('Bạc hà', 0xFFD6F5EA, 0xFFA8E6CF),
  ('Quả đào', 0xFFFFE4D6, 0xFFFFC4A8),
  ('Bầu trời', 0xFFDCEBFF, 0xFFB5D3FF),
  ('Hoàng hôn', 0xFFFFE0EC, 0xFFFFD6A8),
];

/// Biểu tượng gợi ý cho sổ.
const notebookIcons = ['book', 'idea', 'school', 'work', 'home', 'heart', 'star', 'palette', 'music', 'food', 'flight', 'pets'];

Gradient? coverGradient(int cover, Brightness b) {
  if (cover <= 0 || cover >= notebookCovers.length) return null;
  final c = notebookCovers[cover];
  var a = Color(c.$2), z = Color(c.$3);
  if (b == Brightness.dark) {
    // Trên nền tối: giảm độ sáng để chữ sáng vẫn đọc được.
    a = Color.lerp(a, const Color(0xFF1C1B2E), 0.72)!;
    z = Color.lerp(z, const Color(0xFF1C1B2E), 0.62)!;
  }
  return LinearGradient(colors: [a, z], begin: Alignment.topLeft, end: Alignment.bottomRight);
}

/// 5.4: dải màu từ màu riêng của sổ (nhạt dần), dịu đi trên nền tối.
Gradient colorGradient(Color c, Brightness b) {
  var a = Color.lerp(c, Colors.white, .80)!, z = Color.lerp(c, Colors.white, .55)!;
  if (b == Brightness.dark) {
    a = Color.lerp(c, const Color(0xFF1C1B2E), 0.78)!;
    z = Color.lerp(c, const Color(0xFF1C1B2E), 0.6)!;
  }
  return LinearGradient(colors: [a, z], begin: Alignment.topLeft, end: Alignment.bottomRight);
}

/// Đầu trang của sổ đang lọc: biểu tượng, ảnh bìa (nếu có), số ghi chú và nút sửa.
class NotebookBanner extends StatelessWidget {
  const NotebookBanner({super.key, required this.meta, required this.count});
  final NotebookMeta meta;
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final own = context.select<AppState, int?>((s) => s.notebookColors[meta.name]);
    final g = coverGradient(meta.cover, Theme.of(context).brightness) ??
        (own == null ? null : colorGradient(Color(own), Theme.of(context).brightness));
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.sm),
      child: Container(
        decoration: BoxDecoration(
          gradient: g,
          color: g == null ? scheme.surfaceContainerHighest : null,
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        padding: EdgeInsets.fromLTRB(Gap.md, g == null ? Gap.sm : Gap.xl, Gap.xs, Gap.sm),
        child: Row(children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: scheme.surface.withValues(alpha: 0.85),
            child: Icon(iconNamed(meta.icon), color: own == null ? scheme.primary : Color(own)),
          ),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(meta.name, style: Theme.of(context).textTheme.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
              Text('$count ghi chú', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          IconButton(
            tooltip: 'Đổi biểu tượng và ảnh bìa của sổ',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => editNotebook(context, meta),
          ),
        ]),
      ),
    );
  }
}

Future<void> editNotebook(BuildContext context, NotebookMeta meta) async {
  final state = context.read<AppState>();
  final result = await showModalBottomSheet<(NotebookMeta, int?)>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _NotebookEditor(meta: meta, color: state.notebookColors[meta.name]),
  );
  if (result != null) {
    await state.saveNotebookMeta(result.$1);
    await state.setNotebookColor(meta.name, result.$2);
  }
}

class _NotebookEditor extends StatefulWidget {
  const _NotebookEditor({required this.meta, this.color});
  final NotebookMeta meta;
  final int? color;
  @override
  State<_NotebookEditor> createState() => _NotebookEditorState();
}

class _NotebookEditorState extends State<_NotebookEditor> {
  late String _icon = widget.meta.icon;
  late int _cover = widget.meta.cover;
  late int? _color = widget.color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Sổ "${widget.meta.name}"', style: text.titleLarge),
          const SizedBox(height: Gap.lg),
          Text('Biểu tượng', style: text.titleSmall),
          const SizedBox(height: Gap.sm),
          Wrap(spacing: Gap.xs, runSpacing: Gap.xs, children: [
            for (final i in notebookIcons)
              Semantics(
                selected: i == _icon,
                child: IconButton(
                  tooltip: 'Biểu tượng $i',
                  isSelected: i == _icon,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: i == _icon ? scheme.primaryContainer : null,
                  ),
                  icon: Icon(iconNamed(i), color: i == _icon ? scheme.onPrimaryContainer : null),
                  onPressed: () => setState(() => _icon = i),
                ),
              ),
          ]),
          const SizedBox(height: Gap.lg),
          Text('Ảnh bìa', style: text.titleSmall),
          const SizedBox(height: Gap.sm),
          Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
            for (var c = 0; c < notebookCovers.length; c++)
              ChoiceChip(
                avatar: c == 0
                    ? const Icon(Icons.block_rounded, size: 18)
                    : Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(shape: BoxShape.circle, gradient: coverGradient(c, Brightness.light)),
                      ),
                label: Text(notebookCovers[c].$1),
                selected: _cover == c,
                onSelected: (_) => setState(() => _cover = c),
              ),
          ]),
          const SizedBox(height: Gap.sm),
          Text('Ảnh bìa là họa tiết màu có sẵn. Không chọn ảnh bìa thì sổ dùng màu riêng bên dưới.', style: text.bodySmall),
          const SizedBox(height: Gap.lg),
          Text('Màu sổ', style: text.titleSmall),
          const SizedBox(height: Gap.sm),
          Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
            ChoiceChip(
              avatar: const Icon(Icons.block_rounded, size: 18),
              label: const Text('Theo chủ đề'),
              selected: _color == null,
              onSelected: (_) => setState(() => _color = null),
            ),
            ChoiceChip(
              avatar: CircleAvatar(radius: 9, backgroundColor: _color == null ? scheme.outlineVariant : Color(_color!)),
              label: Text(_color == null ? 'Chọn màu' : 'Đổi màu'),
              selected: _color != null,
              onSelected: (_) async {
                final c = await pickColor(context, initial: Color(_color ?? scheme.primary.toARGB32()), title: 'Màu sổ');
                if (c != null) setState(() => _color = c.toARGB32());
              },
            ),
          ]),
          const SizedBox(height: Gap.xl),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
            const SizedBox(width: Gap.sm),
            FilledButton(
              onPressed: () => Navigator.pop(context, (NotebookMeta(name: widget.meta.name, icon: _icon, cover: _cover), _color)),
              child: const Text('Lưu'),
            ),
          ]),
        ]),
      ),
    );
  }
}
