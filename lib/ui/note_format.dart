import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Bảng màu nền ghi chú: ít màu, đủ tương phản với chữ ở cả nền sáng và tối.
/// Chỉ số 0 = màu mặc định của thẻ.
const noteColorNames = ['Mặc định', 'Mint', 'Đào', 'Lavender', 'Trời', 'Chanh', 'Hồng', 'Xô thơm'];
const _light = [0, 0xFFE2F7F0, 0xFFFFECE2, 0xFFF1ECFF, 0xFFE3F0FF, 0xFFFFF6D6, 0xFFFFE8F0, 0xFFEBF3E4];
const _dark = [0, 0xFF1D3B33, 0xFF422A20, 0xFF2E274E, 0xFF1C2E49, 0xFF393319, 0xFF442438, 0xFF273524];

Color? noteBackground(BuildContext context, int index) {
  if (index <= 0 || index >= _light.length) return null;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return Color(dark ? _dark[index] : _light[index]);
}

/// Một dòng ghi chú đã phân loại. Ghi chú lưu dạng chữ thường với ký hiệu đơn
/// giản để luôn đọc được (kể cả trong file sao lưu):
/// "# " tiêu đề, "- " gạch đầu dòng, "- [ ] " / "- [x] " mục checklist.
enum LineKind { text, heading, bullet, todo, done }

class NoteLine {
  final LineKind kind;
  final String text;
  const NoteLine(this.kind, this.text);
}

NoteLine parseLine(String raw) {
  final l = raw.trimLeft();
  if (l.startsWith('- [ ] ')) return NoteLine(LineKind.todo, l.substring(6));
  if (l == '- [ ]') return const NoteLine(LineKind.todo, '');
  if (l.startsWith('- [x] ') || l.startsWith('- [X] ')) return NoteLine(LineKind.done, l.substring(6));
  if (l.startsWith('# ')) return NoteLine(LineKind.heading, l.substring(2));
  if (l.startsWith('- ') || l.startsWith('• ')) return NoteLine(LineKind.bullet, l.substring(2));
  return NoteLine(LineKind.text, raw);
}

const prefixOf = {
  LineKind.heading: '# ',
  LineKind.bullet: '- ',
  LineKind.todo: '- [ ] ',
  LineKind.done: '- [x] ',
  LineKind.text: '',
};

/// Đổi kiểu của dòng chứa vị trí [offset]. Bấm lại cùng kiểu thì bỏ kiểu.
/// Trả về nội dung mới và vị trí con trỏ mới.
(String, int) toggleLineKind(String text, int offset, LineKind kind) {
  final pos = offset.clamp(0, text.length);
  final start = text.lastIndexOf('\n', pos == 0 ? 0 : pos - 1) + 1;
  final endIdx = text.indexOf('\n', pos);
  final end = endIdx == -1 ? text.length : endIdx;
  final line = text.substring(start, end);
  final parsed = parseLine(line);
  final same = parsed.kind == kind || (kind == LineKind.todo && parsed.kind == LineKind.done);
  final body = parsed.kind == LineKind.text ? line : parsed.text;
  final newLine = same ? body : '${prefixOf[kind]}$body';
  final out = text.replaceRange(start, end, newLine);
  final cursor = (pos + newLine.length - line.length).clamp(start, start + newLine.length);
  return (out, cursor);
}

/// Đánh dấu / bỏ đánh dấu mục checklist ở dòng [lineIndex].
String toggleTodoAt(String text, int lineIndex) {
  final lines = text.split('\n');
  if (lineIndex < 0 || lineIndex >= lines.length) return text;
  final p = parseLine(lines[lineIndex]);
  if (p.kind == LineKind.todo) lines[lineIndex] = '- [x] ${p.text}';
  if (p.kind == LineKind.done) lines[lineIndex] = '- [ ] ${p.text}';
  return lines.join('\n');
}

/// Khi người dùng vừa xuống dòng sau một mục danh sách: tự thêm ký hiệu cho
/// dòng mới; nếu mục vừa rồi trống thì kết thúc danh sách. Trả về null nếu
/// không cần đổi gì.
(String, int)? continueList(String before, String after, int cursor) {
  if (after.length != before.length + 1 || cursor <= 0 || cursor > after.length) return null;
  if (after[cursor - 1] != '\n') return null;
  if (after.substring(0, cursor - 1) != before.substring(0, cursor - 1)) return null;
  final prevStart = after.lastIndexOf('\n', cursor - 2) + 1;
  final prev = after.substring(prevStart, cursor - 1);
  final p = parseLine(prev);
  if (p.kind != LineKind.bullet && p.kind != LineKind.todo && p.kind != LineKind.done) return null;
  if (p.text.trim().isEmpty) {
    // Mục trống: bỏ ký hiệu và dòng mới, kết thúc danh sách.
    final out = after.replaceRange(prevStart, cursor, '');
    return (out, prevStart);
  }
  final prefix = p.kind == LineKind.bullet ? '- ' : '- [ ] ';
  final out = after.replaceRange(cursor, cursor, prefix);
  return (out, cursor + prefix.length);
}

/// Xem trước nội dung ghi chú trên thẻ: tiêu đề in đậm, gạch đầu dòng, ô
/// checklist bấm được (nếu có [onToggle]).
class NotePreview extends StatelessWidget {
  const NotePreview({super.key, required this.content, this.maxLines = 6, this.onToggle, this.color, this.full = false});
  final String content;
  final bool full; // Hiện đầy đủ (không cắt dòng) trong màn soạn.
  final int maxLines;
  final void Function(int lineIndex)? onToggle;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyMedium?.copyWith(color: color ?? theme.colorScheme.onSurfaceVariant);
    final lines = content.trimRight().split('\n');
    final out = <Widget>[];
    for (var i = 0; i < lines.length && out.length < maxLines; i++) {
      final p = parseLine(lines[i]);
      if (p.kind == LineKind.text && p.text.trim().isEmpty) {
        if (full) out.add(const SizedBox(height: 12));
        continue;
      }
      switch (p.kind) {
        case LineKind.heading:
          out.add(Text(p.text, maxLines: full ? null : 2, overflow: full ? null : TextOverflow.ellipsis,
              style: base?.copyWith(fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface)));
        case LineKind.bullet:
          out.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('•  ', style: base),
            Expanded(child: Text(p.text, maxLines: full ? null : 2, overflow: full ? null : TextOverflow.ellipsis, style: base)),
          ]));
        case LineKind.todo:
        case LineKind.done:
          final done = p.kind == LineKind.done;
          final row = Row(children: [
            Icon(done ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                size: 20, color: done ? theme.colorScheme.primary : base?.color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(p.text,
                  maxLines: full ? null : 2,
                  overflow: full ? null : TextOverflow.ellipsis,
                  style: base?.copyWith(decoration: done ? TextDecoration.lineThrough : null)),
            ),
          ]);
          final idx = i;
          out.add(onToggle == null
              ? row
              : Semantics(
                  checked: done,
                  button: true,
                  label: p.text,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onToggle!(idx);
                    },
                    child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 40), child: row),
                  ),
                ));
        case LineKind.text:
          out.add(Text(p.text, maxLines: full ? null : 3, overflow: full ? null : TextOverflow.ellipsis, style: base));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: out);
  }
}

/// Vị trí (số dòng) của các mục checklist trong [content].
List<int> todoLineIndexes(String content) {
  final lines = content.split('\n');
  return [
    for (var i = 0; i < lines.length; i++)
      if (parseLine(lines[i]).kind == LineKind.todo || parseLine(lines[i]).kind == LineKind.done) i,
  ];
}

/// Đếm tiến độ checklist trong [content]: `(số mục xong, tổng số mục)`.
({int done, int total}) todoProgress(String content) {
  var done = 0;
  var total = 0;
  for (final line in content.split('\n')) {
    final k = parseLine(line).kind;
    if (k == LineKind.todo) {
      total++;
    } else if (k == LineKind.done) {
      total++;
      done++;
    }
  }
  return (done: done, total: total);
}

/// Sắp xếp lại các mục checklist theo [order] (chỉ số trong danh sách mục,
/// không phải số dòng). Các dòng khác giữ nguyên chỗ; các mục lấp lần lượt
/// vào những vị trí checklist cũ.
String reorderTodos(String content, List<int> order) {
  final lines = content.split('\n');
  final idx = todoLineIndexes(content);
  if (order.length != idx.length || order.toSet().length != idx.length) return content;
  final items = [for (final i in idx) lines[i]];
  for (var k = 0; k < idx.length; k++) {
    lines[idx[k]] = items[order[k]];
  }
  return lines.join('\n');
}
