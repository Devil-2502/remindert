import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/v8_db.dart';
import '../ui/note_format.dart';
import '../ui/theme.dart';
import 'feedback.dart';

/// Ảnh của một ghi chú: lưới ảnh thu nhỏ, chạm để xem lớn, có nút gỡ ảnh.
class NoteImages extends StatelessWidget {
  const NoteImages({super.key, required this.noteId});
  final int noteId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final imgs = state.noteImages[noteId] ?? const <NoteImage>[];
    if (imgs.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Gap.md),
      child: Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
        for (var i = 0; i < imgs.length; i++)
          Semantics(
            button: true,
            label: 'Ảnh ${i + 1} trên ${imgs.length}. Chạm để xem lớn',
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.md),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                fullscreenDialog: true,
                builder: (_) => _ImageViewer(img: imgs[i], dir: state.imagesDir),
              )),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.md),
                child: Image.file(
                  File(p.join(state.imagesDir, imgs[i].file)),
                  width: 104,
                  height: 104,
                  fit: BoxFit.cover,
                  cacheWidth: 312,
                  errorBuilder: (_, _, _) => Container(
                    width: 104,
                    height: 104,
                    color: context.colors.surfaceContainerHigh,
                    child: const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.img, required this.dir});
  final NoteImage img;
  final String dir;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: const Text('Ảnh trong ghi chú'),
          actions: [
            IconButton(
              tooltip: 'Gỡ ảnh khỏi ghi chú',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                final state = context.read<AppState>();
                final nav = Navigator.of(context);
                final messenger = ScaffoldMessenger.of(context);
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Gỡ ảnh này?'),
                    content: const Text('Ảnh sẽ bị xoá khỏi ghi chú và khỏi máy.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Giữ lại')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Gỡ ảnh')),
                    ],
                  ),
                );
                if (ok != true) return;
                try {
                  await state.removeNoteImage(img.id);
                  nav.pop();
                  showMessage(messenger, 'Đã gỡ ảnh.');
                } catch (e) {
                  showMessage(messenger, friendlyError('gỡ ảnh', e), error: true);
                }
              },
            ),
          ],
        ),
        body: Center(
          child: InteractiveViewer(
            maxScale: 5,
            child: Image.file(File(p.join(dir, img.file)), semanticLabel: 'Ảnh trong ghi chú'),
          ),
        ),
      );
}

/// Bảng sắp xếp checklist: kéo thả, hoặc dùng nút Lên / Xuống (trợ năng).
/// Trả về nội dung mới, null nếu huỷ.
Future<String?> showChecklistSorter(BuildContext context, String content) {
  final lines = content.split('\n');
  final idx = todoLineIndexes(content);
  final order = List<int>.generate(idx.length, (i) => i);
  return showModalBottomSheet<String>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
      void move(int from, int to) => setState(() {
            final v = order.removeAt(from);
            order.insert(to, v);
          });
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.page),
              child: Row(children: [
                Expanded(child: Text('Sắp xếp checklist', style: ctx.text.titleLarge)),
                FilledButton(onPressed: () => Navigator.pop(ctx, reorderTodos(content, order)), child: const Text('Xong')),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.sm),
              child: Text('Giữ và kéo biểu tượng ở cuối dòng, hoặc dùng nút mũi tên.',
                  style: ctx.text.bodySmall?.copyWith(color: ctx.status.subtle)),
            ),
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: order.length,
                onReorderItem: (a, b) => move(a, b),
                itemBuilder: (ctx, i) {
                  final line = parseLine(lines[idx[order[i]]]);
                  return ListTile(
                    key: ValueKey(order[i]),
                    leading: Icon(line.kind == LineKind.done ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded),
                    title: Text(line.text.isEmpty ? '(trống)' : line.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(tooltip: 'Lên', icon: const Icon(Icons.arrow_upward_rounded), onPressed: i == 0 ? null : () => move(i, i - 1)),
                      IconButton(
                          tooltip: 'Xuống',
                          icon: const Icon(Icons.arrow_downward_rounded),
                          onPressed: i == order.length - 1 ? null : () => move(i, i + 1)),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.drag_indicator_rounded)),
                      ),
                    ]),
                  );
                },
              ),
            ),
          ]),
        ),
      );
    }),
  );
}
