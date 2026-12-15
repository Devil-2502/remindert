import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../ui/panda.dart' show defaultPanda;
import '../ui/cat.dart' show CatMood, CatView;
import '../ui/theme.dart';
import 'feedback.dart';
import 'format.dart';

Future<void> openAlarm(BuildContext context, int taskId) =>
    Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => AlarmScreen(taskId: taskId)));

/// Màn báo thức (mở khi chạm thông báo báo thức hoặc hiện trên màn hình khoá).
/// Nút lớn: Xong, Hoãn 5 / 10 / 30 phút.
class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key, required this.taskId});
  final int taskId;

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> {
  bool _busy = false;

  Future<void> _run(Future<void> Function(AppState s, Task t) f) async {
    if (_busy) return;
    final state = context.read<AppState>();
    final t = state.taskById(widget.taskId);
    if (t == null) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      await state.stopAlarm(t.id!);
      await f(state, t);
      if (nav.canPop()) nav.pop();
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      showMessage(messenger, friendlyError('cập nhật việc', e), error: true);
    }
  }

  Future<void> _snooze(int min) => _run((s, t) async {
        final r = await s.snooze(t, DateTime.now().add(Duration(minutes: min)));
        if (r != null && mounted) {
          final msg = describeSchedule(r, s.permission, prefix: 'Đã hoãn $min phút.');
          showMessage(ScaffoldMessenger.of(context), msg.text, error: msg.error);
        }
      });

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = state.taskById(widget.taskId);
    final pet = state.housePet;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          IconButton(tooltip: 'Đóng', icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.maybePop(context)),
        ],
      ),
      body: SafeArea(
        child: t == null || t.done
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(Gap.xl),
                  child: Text(t == null ? 'Việc này không còn nữa.' : 'Việc này đã xong rồi.',
                      textAlign: TextAlign.center, style: context.text.titleMedium),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(Gap.md),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            context.colors.primary.withValues(alpha: .22),
                            context.colors.primary.withValues(alpha: .0),
                          ],
                        ),
                      ),
                      child: ExcludeSemantics(
                        child: CatView(
                          pet: pet ?? defaultPanda(DateTime.now()),
                          size: 140,
                          mood: CatMood.happy,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: Gap.md),
                  Text(formatTime(t.remindBase ?? DateTime.now()),
                      textAlign: TextAlign.center, style: context.text.displayMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: Gap.sm),
                  Semantics(
                    header: true,
                    child: Text(t.title, textAlign: TextAlign.center, style: context.text.headlineSmall),
                  ),
                  if (t.description.isNotEmpty) ...[
                    const SizedBox(height: Gap.xs),
                    Text(t.description, textAlign: TextAlign.center, style: context.text.bodyLarge),
                  ],
                  const SizedBox(height: Gap.xl),
                  SizedBox(
                    height: 64,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : () => _run((s, t) async => s.complete(t)),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Xong'),
                    ),
                  ),
                  const SizedBox(height: Gap.lg),
                  Text(
                    'Hoãn lại',
                    textAlign: TextAlign.center,
                    style: context.text.labelMedium?.copyWith(color: context.status.subtle),
                  ),
                  const SizedBox(height: Gap.sm),
                  Row(children: [
                    for (final m in const [5, 10, 30]) ...[
                      Expanded(
                        child: Semantics(
                          button: true,
                          label: 'Hoãn $m phút',
                          excludeSemantics: true,
                          child: SizedBox(
                            height: 52,
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: Gap.xs)),
                              onPressed: _busy ? null : () => _snooze(m),
                              child: Text('+$m phút', maxLines: 1, softWrap: false, overflow: TextOverflow.fade),
                            ),
                          ),
                        ),
                      ),
                      if (m != 30) const SizedBox(width: Gap.sm),
                    ],
                  ]),
                ],
              ),
      ),
    );
  }
}
