import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../data/v8_db.dart' show NoteImage;

import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/vi_text.dart';
import '../ui/note_format.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';
import 'note_editor.dart';
import 'tag_widgets.dart';
import 'notebook_widgets.dart';
import '../ui/icons.dart';

/// Ghi chú dạng lưới hoặc danh sách (ghi nhớ lựa chọn), có tìm kiếm.
/// Ghi chú đã ghim ở nhóm riêng phía trên; trong mỗi nhóm, mới sửa đứng trước.
/// Số cột tự đổi theo bề rộng; chiều cao thẻ theo nội dung nên đọc tốt khi
/// tăng cỡ chữ.
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _search = TextEditingController();
  String? _book; // null = mọi sổ.

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.loading) return const Center(child: CircularProgressIndicator(semanticsLabel: 'Đang tải'));
    final q = _search.text.trim();
    final books = state.notebooks;
    if (_book != null && !books.contains(_book)) _book = null;
    final notes = state.notes
        .where(
          (n) =>
              (_book == null || n.notebook == _book) &&
              (q.isEmpty || !n.secret) &&
              matchesQuery(q, [n.title, n.content, n.tag, n.notebook]),
        )
        .toList();
    final pinned = notes.where((n) => n.pinned).toList();
    final others = notes.where((n) => !n.pinned).toList();
    final grid = state.notesAsGrid;

    Widget body;
    if (state.notes.isEmpty) {
      body = StateView(
        kind: StateKind.empty,
        icon: Icons.sticky_note_2_rounded,
        title: 'Chưa có ghi chú nào',
        message: 'Ghi lại ý tưởng, danh sách hay bất cứ điều gì. Ghi chú tự lưu khi bạn gõ.',
        actionLabel: 'Viết ghi chú',
        onAction: () => openNoteEditor(context, null),
      );
    } else if (notes.isEmpty) {
      body = StateView(
        kind: StateKind.noResults,
        title: 'Không tìm thấy ghi chú',
        message: q.isEmpty ? 'Sổ "$_book" chưa có ghi chú.' : 'Không có ghi chú nào chứa "$q".',
        actionLabel: 'Xem tất cả',
        onAction: () => setState(() {
          _search.clear();
          _book = null;
        }),
      );
    } else {
      body = LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth - 2 * Gap.page;
          final cols = grid ? (width / 170).floor().clamp(1, 4) : 1;
          // 5.1: lưới masonry dựng dần theo "dải" (mỗi dải vài hàng) để cuộn
          // mượt với hàng trăm ghi chú; trong dải, thẻ vào cột đang thấp nhất.
          final band = cols * 6;
          final rows = <Widget Function()>[];
          void section(String title, int count, IconData icon, List<Note> list) {
            rows.add(() => SectionHeader(title, count: count, icon: icon));
            for (var i = 0; i < list.length; i += band) {
              final chunk = list.sublist(i, (i + band).clamp(0, list.length));
              rows.add(
                () => _Masonry(
                  columns: cols,
                  heights: [for (final n in chunk) estimateNoteHeight(n, hasCover: _coverOf(state, n) != null, compact: !grid)],
                  children: [for (final n in chunk) _NoteCard(note: n, compact: !grid)],
                ),
              );
            }
          }

          if (pinned.isNotEmpty) section('Đã ghim', pinned.length, Icons.push_pin_rounded, pinned);
          if (others.isNotEmpty) {
            section(pinned.isEmpty ? 'Mới sửa gần đây' : 'Khác', others.length, Icons.sticky_note_2_rounded, others);
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.fabClearance),
            itemCount: rows.length,
            itemBuilder: (_, i) => rows[i](),
          );
        },
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.sm, Gap.xs),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Tìm ghi chú',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xoá nội dung tìm',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => setState(_search.clear),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: Gap.xs),
              IconButton(
                tooltip: grid ? 'Đang xem dạng lưới, chuyển sang danh sách' : 'Đang xem dạng danh sách, chuyển sang lưới',
                icon: Icon(grid ? Icons.view_agenda_rounded : Icons.grid_view_rounded),
                onPressed: () => state.setNotesAsGrid(!grid),
              ),
            ],
          ),
        ),
        if (books.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.xs),
              child: Row(
                children: [
                  for (final b in [null, ...books])
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.sm),
                      child: ChoiceChip(
                        avatar: b == null
                            ? null
                            : Icon(iconNamed(state.notebookOf(b).icon),
                                size: 18, color: state.notebookColors[b] == null ? null : Color(state.notebookColors[b]!)),
                        label: Text(b ?? 'Tất cả sổ'),
                        selected: _book == b,
                        onSelected: (_) => setState(() => _book = b),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (_book != null) NotebookBanner(meta: state.notebookOf(_book!), count: state.notes.where((n) => n.notebook == _book).length),
        Expanded(child: body),
      ],
    );
  }
}

/// Ước lượng chiều cao thẻ (đơn vị tương đối) để xếp cột cân.
double estimateNoteHeight(Note n, {bool hasCover = false, bool compact = false}) {
  final lines = n.secret
      ? 0
      : n.content.trim().isEmpty
      ? 0
      : n.content.split('\n').length.clamp(1, compact ? 3 : 8);
  final titleLines = n.title.length > 22 ? 2 : 1;
  return 64 + titleLines * 22 + lines * 20 + (hasCover ? 110 : 0);
}

/// Lưới nhiều cột, mỗi cột cao theo nội dung (không cắt chữ). Mỗi thẻ vào
/// cột đang thấp nhất theo [heights] ước lượng.
class _Masonry extends StatelessWidget {
  const _Masonry({required this.columns, required this.children, this.heights});
  final int columns;
  final List<Widget> children;
  final List<double>? heights;

  @override
  Widget build(BuildContext context) {
    if (columns == 1) {
      return Column(
        children: [
          for (final c in children)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: c,
            ),
        ],
      );
    }
    final cols = List.generate(columns, (_) => <Widget>[]);
    final sum = List<double>.filled(columns, 0);
    for (var i = 0; i < children.length; i++) {
      var c = 0;
      for (var k = 1; k < columns; k++) {
        if (sum[k] < sum[c] - 0.5) c = k;
      }
      sum[c] += heights?[i] ?? 1;
      cols[c].add(
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.sm),
          child: children[i],
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var c = 0; c < columns; c++) ...[if (c > 0) const SizedBox(width: Gap.sm), Expanded(child: Column(children: cols[c]))],
      ],
    );
  }
}

/// Ảnh bìa: ảnh đầu tiên của ghi chú (không dùng cho ghi chú bí mật).
NoteImage? _coverOf(AppState state, Note n) {
  if (n.secret || n.id == null) return null;
  final imgs = state.noteImages[n.id];
  return imgs == null || imgs.isEmpty ? null : imgs.first;
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note, required this.compact});
  final Note note;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final state = context.read<AppState>();
    final bg = noteBackground(context, note.color);
    final isDark = context.isDark;
    return Material(
      color: bg ?? colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
        side: BorderSide(
          color: bg != null
              ? Color.lerp(bg, isDark ? Colors.white : colors.outline, isDark ? .14 : .16)!
              : colors.outlineVariant.withValues(alpha: isDark ? .32 : .48),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openNoteEditor(context, note),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_coverOf(state, note) case final img?)
              SizedBox(
                height: compact ? 80 : 110,
                child: Image.file(
                  File(p.join(state.imagesDir, img.file)),
                  fit: BoxFit.cover,
                  cacheWidth: 480,
                  semanticLabel: 'Ảnh bìa ghi chú',
                  errorBuilder: (_, _, _) => ColoredBox(color: colors.surfaceContainerHighest),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.md, Gap.xs, 0, Gap.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: Gap.md),
                          child: note.secret
                              ? Row(
                                  children: [
                                    Icon(Icons.lock_rounded, size: 18, color: colors.primary),
                                    const SizedBox(width: Gap.xs),
                                    Expanded(child: Text('Ghi chú bí mật', style: context.text.titleMedium)),
                                  ],
                                )
                              : Text(note.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                        ),
                      ),
                      IconButton(
                        tooltip: note.pinned
                            ? 'Bỏ ghim "${note.secret ? 'ghi chú bí mật' : note.title}"'
                            : 'Ghim "${note.secret ? 'ghi chú bí mật' : note.title}"',
                        isSelected: note.pinned,
                        icon: Icon(Icons.push_pin_rounded, color: context.status.subtle, size: 20),
                        selectedIcon: Icon(Icons.push_pin_rounded, color: colors.primary, size: 20),
                        onPressed: () => state.togglePin(note).catchError((Object e) {
                          if (context.mounted) showMessage(ScaffoldMessenger.of(context), friendlyError('ghim ghi chú', e), error: true);
                        }),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!note.secret && (state.noteImages[note.id]?.length ?? 0) > 1)
                          Padding(
                            padding: const EdgeInsets.only(bottom: Gap.xs),
                            child: MetaItem(icon: Icons.image_outlined, text: '${state.noteImages[note.id]!.length} ảnh'),
                          ),
                        if (note.content.trim().isNotEmpty) ...[
                          NotePreview(
                            content: note.content,
                            maxLines: compact ? 3 : 8,
                            onToggle: (i) => state.toggleNoteTodo(note, i, toggleTodoAt).catchError((Object e) {
                              if (context.mounted) {
                                showMessage(ScaffoldMessenger.of(context), friendlyError('lưu ghi chú', e), error: true);
                              }
                            }),
                          ),
                          const SizedBox(height: Gap.sm),
                        ],
                        Wrap(
                          spacing: Gap.md,
                          runSpacing: Gap.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (!note.secret)
                              () {
                                final prog = todoProgress(note.content);
                                if (prog.total == 0) return const SizedBox.shrink();
                                final allDone = prog.done == prog.total;
                                final tone = allDone ? context.status.done : colors.primary;
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: tone.withValues(alpha: isDark ? .20 : .12),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    Icon(allDone ? Icons.check_circle_rounded : Icons.checklist_rounded, size: 13, color: tone),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${prog.done}/${prog.total}',
                                      style: context.text.labelSmall?.copyWith(color: tone, fontWeight: FontWeight.w700),
                                    ),
                                  ]),
                                );
                              }(),
                            if (note.notebook.isNotEmpty)
                              MetaItem(icon: iconNamed(context.read<AppState>().notebookOf(note.notebook).icon), text: note.notebook),
                            if (note.tag.isNotEmpty) TagLabel(note.tag),
                            Text(
                              'Sửa ${formatDue(note.updatedAt).toLowerCase()}',
                              style: context.text.bodySmall?.copyWith(color: context.status.subtle),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
