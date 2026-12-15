import 'package:material_ui/material_ui.dart';

import '../online/ai.dart';
import '../online/online_service.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// "Chia nhỏ" bằng AI. Hỏi đồng ý (lần đầu), gửi tên việc (và ghi chú nếu
/// người dùng chọn), rồi cho sửa danh sách bước trước khi thêm vào việc.
/// Trả về các bước được chọn, hoặc null nếu huỷ.
Future<List<String>?> openAiBreakdown(
  BuildContext context,
  OnlineService svc, {
  required String title,
  required String notes,
}) async {
  if (title.trim().isEmpty) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: const Text('Nhập tên việc trước, AI cần biết việc là gì để chia nhỏ.'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu'))],
      ),
    );
    return null;
  }
  var sendNotes = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Chia nhỏ bằng AI'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'App sẽ gửi tên việc tới máy chủ của bạn, máy chủ gửi tiếp tới Claude (Anthropic) để gợi ý '
                'các bước. Không gửi việc khác, ghi chú khác hay thông tin cá nhân.',
              ),
              const SizedBox(height: Gap.md),
              Text('"${title.trim()}"', style: Theme.of(ctx).textTheme.titleSmall),
              if (notes.trim().isNotEmpty)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: sendNotes,
                  onChanged: (v) => set(() => sendNotes = v ?? false),
                  title: const Text('Gửi kèm phần ghi chú của việc này'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Gửi và chia nhỏ')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return null;
  if (!svc.aiConsent) await svc.setAiConsent(true);
  if (!context.mounted) return null;
  return showModalBottomSheet<List<String>>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => AiStepsSheet(load: () => svc.ai.split(title.trim(), notes: sendNotes ? notes : '')),
  );
}

class AiStepsSheet extends StatefulWidget {
  const AiStepsSheet({super.key, required this.load});
  final Future<List<StepDraft>> Function() load;
  @override
  State<AiStepsSheet> createState() => _AiStepsSheetState();
}

class _AiStepsSheetState extends State<AiStepsSheet> {
  List<(TextEditingController, int)>? _steps;
  final Set<int> _off = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() {
      _error = null;
      _steps = null;
    });
    try {
      final r = await widget.load();
      if (!mounted) return;
      setState(() {
        _steps = [for (final s in r) (TextEditingController(text: s.title), s.minutes)];
        _off.clear();
        if (r.isEmpty) _error = 'AI không gợi ý được bước nào cho việc này.';
      });
    } catch (e) {
      if (mounted) setState(() => _error = onlineErrorText(e));
    }
  }

  @override
  void dispose() {
    for (final (c, _) in _steps ?? const <(TextEditingController, int)>[]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Các bước gợi ý', style: context.text.titleLarge),
            const SizedBox(height: Gap.xs),
            Text('Sửa chữ, bỏ chọn bước không cần, rồi thêm vào việc.', style: context.text.bodyMedium),
            const SizedBox(height: Gap.md),
            if (_error != null) ...[
              InfoBanner(
                tone: Tone.error,
                text: _error!,
                action: TextButton(onPressed: _run, child: const Text('Thử lại')),
              ),
            ] else if (steps == null)
              const Padding(
                padding: EdgeInsets.all(Gap.xl),
                child: Center(child: CircularProgressIndicator(semanticsLabel: 'Đang chờ gợi ý')),
              )
            else
              Column(
                children: [
                  for (var i = 0; i < steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gap.sm),
                      child: Row(
                        children: [
                          Checkbox(
                            value: !_off.contains(i),
                            onChanged: (v) => setState(() => v == true ? _off.remove(i) : _off.add(i)),
                          ),
                          Expanded(
                            child: TextField(
                              controller: steps[i].$1,
                              maxLines: null,
                              decoration: InputDecoration(
                                isDense: true,
                                suffixText: steps[i].$2 > 0 ? '${steps[i].$2} ph' : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            const SizedBox(height: Gap.lg),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: Gap.sm,
              overflowAlignment: OverflowBarAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
                FilledButton(
                  onPressed: steps == null || steps.isEmpty
                      ? null
                      : () => Navigator.pop(context, [
                          for (var i = 0; i < steps.length; i++)
                            if (!_off.contains(i) && steps[i].$1.text.trim().isNotEmpty) steps[i].$1.text.trim(),
                        ]),
                  child: const Text('Thêm vào việc'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
