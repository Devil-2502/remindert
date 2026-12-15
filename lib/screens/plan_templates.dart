import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/v8_db.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'feedback.dart';
import 'format.dart';

/// Chọn một kế hoạch mẫu rồi mở màn sửa trước khi tạo việc.
Future<void> openPlanTemplates(BuildContext context) async {
  final t = await showModalBottomSheet<PlanTemplate>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _PlanPicker(),
  );
  if (t == null || !context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlanEditorScreen(template: t)));
}

class _PlanPicker extends StatelessWidget {
  const _PlanPicker();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final all = [...builtInPlans, ...state.planTemplates];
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
            child: Text('Kế hoạch mẫu', style: context.text.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
            child: Text('Tạo nhiều việc một lần. Bạn xem và sửa từng việc trước khi lưu.',
                style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
          ),
          for (final t in all)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: context.colors.primaryContainer,
                foregroundColor: context.colors.onPrimaryContainer,
                child: Icon(iconNamed(t.icon)),
              ),
              title: Text(t.name),
              subtitle: Text('${t.items.length} việc${t.id == null ? ' · Có sẵn' : ''}'),
              trailing: t.id == null
                  ? null
                  : IconButton(
                      tooltip: 'Xoá mẫu "${t.name}"',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await state.deletePlanTemplate(t.id!);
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

/// Sửa kế hoạch trước khi tạo: đổi tên, ngày, giờ, thời lượng; bỏ hoặc thêm việc.
class PlanEditorScreen extends StatefulWidget {
  const PlanEditorScreen({super.key, required this.template});
  final PlanTemplate template;

  @override
  State<PlanEditorScreen> createState() => _PlanEditorScreenState();
}

class _Row {
  _Row(this.item) : ctrl = TextEditingController(text: item.title);
  PlanItem item;
  final TextEditingController ctrl;
  bool on = true;
  PlanItem get current => item.copyWith(title: ctrl.text);
}

class _PlanEditorScreenState extends State<PlanEditorScreen> {
  late final List<_Row> _rows = [for (final i in widget.template.items) _Row(i)];
  late DateTime _start = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    for (final r in _rows) {
      r.ctrl.dispose();
    }
    super.dispose();
  }

  List<PlanItem> get _chosen => [for (final r in _rows) if (r.on && r.ctrl.text.trim().isNotEmpty) r.current];

  String _when(PlanItem it) {
    final d = DateTime(_start.year, _start.month, _start.day + it.dayOffset);
    final day = it.dayOffset == 0 ? 'Ngày đầu' : formatShortDate(d);
    final m = it.minute;
    if (m == null) return '$day · Chưa đặt giờ';
    final t = '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
    return '$day · $t${it.durationMin > 0 ? ' · ${formatDuration(it.durationMin)}' : ''}';
  }

  Future<void> _editTime(_Row r) async {
    final it = r.item;
    final res = await showModalBottomSheet<PlanItem>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _ItemTimeSheet(item: it, start: _start),
    );
    if (res != null) setState(() => r.item = res.copyWith(title: r.ctrl.text));
  }

  Future<void> _create() async {
    final items = _chosen;
    if (items.isEmpty) {
      showMessage(ScaffoldMessenger.of(context), 'Chưa chọn việc nào.', error: true);
      return;
    }
    setState(() => _saving = true);
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final r = await state.createPlanTasks(planToTasks(items, _start, DateTime.now()));
      nav.pop();
      showMessage(
        messenger,
        r.reminderFailed > 0
            ? 'Đã tạo ${r.changed} việc. ${r.reminderFailed} việc chưa đặt được lời nhắc, bạn kiểm tra quyền thông báo nhé.'
            : 'Đã tạo ${r.changed} việc.',
        error: r.reminderFailed > 0,
      );
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      showMessage(messenger, '${friendlyError('tạo việc', e)} Chưa có việc nào được tạo.', error: true);
    }
  }

  Future<void> _saveAsTemplate() async {
    final items = _chosen;
    if (items.isEmpty) return;
    final ctrl = TextEditingController(text: widget.template.id == null ? '${widget.template.name} của tôi' : widget.template.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lưu thành mẫu'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'Tên mẫu'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Lưu')),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<AppState>().savePlanTemplate(name, items);
      showMessage(messenger, 'Đã lưu mẫu "$name".');
    } catch (e) {
      showMessage(messenger, friendlyError('lưu mẫu', e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _chosen.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.template.name),
        actions: [
          IconButton(
            tooltip: 'Lưu thành mẫu',
            icon: const Icon(Icons.bookmark_add_outlined),
            onPressed: count == 0 ? null : _saveAsTemplate,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: Gap.fabClearance),
        children: [
          ListTile(
            leading: const Icon(Icons.event_rounded),
            title: const Text('Bắt đầu từ ngày'),
            subtitle: Text(formatLongDate(_start)),
            onTap: () async {
              final now = DateTime.now();
              final d = await showDatePicker(
                context: context,
                initialDate: _start,
                firstDate: DateTime(now.year, now.month, now.day),
                lastDate: DateTime(now.year + 2),
              );
              if (d != null) setState(() => _start = d);
            },
          ),
          const Divider(height: 1),
          for (final (i, r) in _rows.indexed)
            Padding(
              key: ObjectKey(r),
              padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.xs, Gap.xs, 0),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Checkbox(
                  value: r.on,
                  semanticLabel: 'Tạo việc ${i + 1}',
                  onChanged: (v) => setState(() => r.on = v ?? false),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    TextField(
                      controller: r.ctrl,
                      enabled: r.on,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(labelText: 'Việc ${i + 1}', isDense: true),
                      onChanged: (_) => setState(() {}),
                    ),
                    TextButton.icon(
                      onPressed: r.on ? () => _editTime(r) : null,
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: Text(_when(r.item)),
                    ),
                  ]),
                ),
                IconButton(
                  tooltip: 'Bỏ việc ${i + 1}',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => setState(() {
                    _rows.remove(r);
                    r.ctrl.dispose();
                  }),
                ),
              ]),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page, vertical: Gap.sm),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => setState(() => _rows.add(_Row(const PlanItem('')))),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Thêm việc'),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Gap.page),
          child: FilledButton.icon(
            onPressed: _saving || count == 0 ? null : _create,
            icon: const Icon(Icons.playlist_add_check_rounded),
            label: Text(_saving ? 'Đang tạo…' : 'Tạo $count việc'),
          ),
        ),
      ),
    );
  }
}

class _ItemTimeSheet extends StatefulWidget {
  const _ItemTimeSheet({required this.item, required this.start});
  final PlanItem item;
  final DateTime start;

  @override
  State<_ItemTimeSheet> createState() => _ItemTimeSheetState();
}

class _ItemTimeSheetState extends State<_ItemTimeSheet> {
  late PlanItem _it = widget.item;

  @override
  Widget build(BuildContext context) {
    final m = _it.minute;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Thời gian', style: context.text.titleLarge),
          const SizedBox(height: Gap.sm),
          Text('Ngày', style: context.text.labelLarge),
          Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
            for (var d = 0; d <= 6; d++)
              ChoiceChip(
                label: Text(d == 0 ? 'Ngày đầu' : formatShortDate(DateTime(widget.start.year, widget.start.month, widget.start.day + d))),
                selected: _it.dayOffset == d,
                onSelected: (_) => setState(() => _it = _it.copyWith(dayOffset: d)),
              ),
          ]),
          const SizedBox(height: Gap.md),
          Text('Giờ', style: context.text.labelLarge),
          Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
            ChoiceChip(
              label: const Text('Không đặt giờ'),
              selected: m == null,
              onSelected: (_) => setState(() => _it = _it.copyWith(clearMinute: true)),
            ),
            ActionChip(
              avatar: const Icon(Icons.schedule_rounded, size: 18),
              label: Text(m == null ? 'Chọn giờ…' : '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}'),
              onPressed: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: m == null ? const TimeOfDay(hour: 8, minute: 0) : TimeOfDay(hour: m ~/ 60, minute: m % 60),
                );
                if (t != null) setState(() => _it = _it.copyWith(minute: t.hour * 60 + t.minute));
              },
            ),
          ]),
          const SizedBox(height: Gap.md),
          Text('Thời lượng', style: context.text.labelLarge),
          Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
            for (final d in const [0, 15, 30, 45, 60, 90])
              ChoiceChip(
                label: Text(d == 0 ? 'Không' : formatDuration(d)),
                selected: _it.durationMin == d,
                onSelected: (_) => setState(() => _it = _it.copyWith(durationMin: d)),
              ),
          ]),
          if (m == null && _it.durationMin > 0)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Text('Việc không có giờ sẽ nằm ở "Chưa xếp lịch", thời lượng chỉ dùng khi bạn xếp giờ.',
                  style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
            ),
          const SizedBox(height: Gap.lg),
          FilledButton(onPressed: () => Navigator.pop(context, _it), child: const Text('Xong')),
        ]),
      ),
    );
  }
}
