import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/quick_parse.dart';
import '../ui/theme.dart';
import 'feedback.dart';
import 'format.dart';

/// Nội dung chia sẻ từ app khác: tách tiêu đề (dòng đầu, tối đa 80 ký tự)
/// và các đường dẫn. Không gửi gì ra ngoài.
({String title, String body, List<String> links}) splitShared(String raw) {
  final text = raw.trim();
  final links = RegExp(r'https?://[^\s<>"]+').allMatches(text).map((m) => m.group(0)!).toList();
  var first = text.split('\n').map((l) => l.trim()).firstWhere((l) => l.isNotEmpty, orElse: () => '');
  if (links.length == 1 && first == links.first) {
    // Chỉ có một đường dẫn: lấy tên miền làm tiêu đề gợi ý.
    first = 'Xem ${Uri.tryParse(links.first)?.host ?? 'đường dẫn'}';
  }
  if (first.length > 80) first = '${first.substring(0, 77)}…';
  return (title: first, body: text, links: links);
}

Future<void> openShareSheet(BuildContext context, String text) => showModalBottomSheet<void>(
  context: context,
  sheetAnimationStyle: context.sheetMotion,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (_) => ShareIntakeSheet(text: text),
);

enum ShareKind { task, note }

/// Nhận văn bản / đường dẫn từ menu Chia sẻ: xem trước, sửa rồi lưu thành
/// việc hoặc ghi chú. Đóng bảng là không lưu gì.
class ShareIntakeSheet extends StatefulWidget {
  const ShareIntakeSheet({super.key, required this.text});
  final String text;
  @override
  State<ShareIntakeSheet> createState() => _ShareIntakeSheetState();
}

class _ShareIntakeSheetState extends State<ShareIntakeSheet> {
  late final _parts = splitShared(widget.text);
  late final _title = TextEditingController(text: _parts.title);
  late final _body = TextEditingController(text: _parts.body);
  late ShareKind _kind = _parts.links.isNotEmpty && _parts.body.length > 120 ? ShareKind.note : ShareKind.task;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Hãy nhập tiêu đề');
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    final state = context.read<AppState>();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (_kind == ShareKind.task) {
        // 5.3: dùng chung bộ đọc câu với Thêm nhanh (giờ, lặp lại, "!!", thời lượng).
        final p = parseQuickAdd(title, state.now);
        final due = p.ambiguous ? null : p.due;
        final body = _body.text.trim() == title ? '' : _body.text.trim();
        final dur = due == null ? 0 : p.durationMin;
        final end = due == null || dur == 0 ? due : due.add(Duration(minutes: dur));
        final rule = due == null ? RepeatRule.none : p.rule;
        await state.saveTask(
          Task(
            title: p.understood && p.title.isNotEmpty && (due != null || !p.hasTime) ? p.title : title,
            description: body,
            dueAt: end,
            durationMin: dur,
            priority: p.high ? Priority.high : Priority.medium,
            rule: rule,
            repeatAnchor: rule.repeats ? end : null,
            occurrenceAt: rule.repeats ? end : null,
            createdAt: state.now,
          ),
        );
        nav.pop();
        showMessage(
          messenger,
          due == null ? 'Đã thêm việc từ nội dung chia sẻ.' : 'Đã thêm việc, hạn ${formatDue(due).toLowerCase()}.',
        );
      } else {
        await state.saveNote(Note(title: title, content: _body.text.trim(), updatedAt: state.now));
        nav.pop();
        showMessage(messenger, 'Đã lưu ghi chú từ nội dung chia sẻ.');
      }
    } catch (e) {
      setState(() {
        _saving = false;
        _error = friendlyError('lưu', e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = context.read<AppState>().now;
    final p = parseQuickAdd(_title.text, now);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      // Nút Lưu / Bỏ qua cố định ở dưới, luôn thấy được phía trên bàn phím.
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Lưu nội dung được chia sẻ', style: context.text.titleLarge),
                  const SizedBox(height: Gap.xs),
                  Text(
                    'Nội dung chỉ lưu trên máy này. Sửa lại trước khi lưu nếu cần.',
                    style: context.text.bodySmall?.copyWith(color: context.status.subtle),
                  ),
                  const SizedBox(height: Gap.md),
                  SegmentedButton<ShareKind>(
                    segments: const [
                      ButtonSegment(value: ShareKind.task, icon: Icon(Icons.task_alt_rounded), label: Text('Việc')),
                      ButtonSegment(
                        value: ShareKind.note,
                        icon: Icon(Icons.sticky_note_2_rounded),
                        label: Text('Ghi chú'),
                      ),
                    ],
                    selected: {_kind},
                    onSelectionChanged: (v) => setState(() => _kind = v.first),
                  ),
                  const SizedBox(height: Gap.md),
                  TextField(
                    controller: _title,
                    maxLines: 2,
                    minLines: 1,
                    onChanged: (_) => setState(() => _error = null),
                    decoration: InputDecoration(labelText: 'Tiêu đề', errorText: _error),
                  ),
                  if (_kind == ShareKind.task && (p.due != null || p.high))
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.xs),
                      child: Text(
                        [
                          if (p.due != null) 'Hạn: ${formatDue(p.due, now: now)}',
                          if (p.due != null && p.rule.repeats) p.rule.describe(p.due!),
                          if (p.high) 'Ưu tiên cao',
                        ].join(' · '),
                        style: context.text.bodySmall?.copyWith(color: context.colors.primary),
                      ),
                    ),
                  const SizedBox(height: Gap.md),
                  TextField(
                    controller: _body,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(labelText: _kind == ShareKind.task ? 'Mô tả' : 'Nội dung'),
                  ),
                  if (_parts.links.isNotEmpty) ...[
                    const SizedBox(height: Gap.sm),
                    for (final l in _parts.links.take(3))
                      Row(
                        children: [
                          Icon(Icons.link_rounded, size: 18, color: context.status.subtle),
                          const SizedBox(width: Gap.xs),
                          Expanded(
                            child: Text(l, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                          ),
                        ],
                      ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.lg),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Bỏ qua')),
                ),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_kind == ShareKind.task ? 'Lưu thành việc' : 'Lưu thành ghi chú'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
