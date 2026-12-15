import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/countdown.dart';
import '../data/lunar.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';

/// [create]: mở thẳng ô thêm sự kiện mới (từ menu nhanh của nút +).
Future<void> openCountdowns(BuildContext context, {bool create = false}) async {
  final nav = Navigator.of(context);
  final route = nav.push(MaterialPageRoute(builder: (_) => const CountdownScreen()));
  if (create) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final ctx = nav.context;
    if (ctx.mounted) await editCountdown(ctx, null);
  }
  await route;
}

const countdownIcons = ['cake', 'flower', 'favorite', 'celebration', 'school', 'flight', 'event'];

/// Danh sách sự kiện đếm ngược.
class CountdownScreen extends StatelessWidget {
  const CountdownScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final list = [...state.countdowns]..sort((a, b) {
        final da = a.daysLeft(state.now), db = b.daysLeft(state.now);
        if ((da < 0) != (db < 0)) return da < 0 ? 1 : -1;
        return da.abs().compareTo(db.abs());
      });
    return Scaffold(
      appBar: AppBar(title: const Text('Đếm ngược')),
      floatingActionButton: FloatingActionButton.extended(
        isExtended: MediaQuery.textScalerOf(context).scale(1) < 1.4,
        tooltip: 'Thêm sự kiện',
        onPressed: () => editCountdown(context, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Thêm sự kiện'),
      ),
      body: SafeArea(
        top: false,
        child: list.isEmpty
            ? const Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.only(bottom: Gap.fabClearance),
                  child: StateView(
                    kind: StateKind.empty,
                    icon: Icons.cake_outlined,
                    title: 'Chưa có sự kiện nào',
                    message: 'Thêm sinh nhật, ngày giỗ (âm lịch), kỳ thi hay chuyến đi để biết còn bao nhiêu ngày.',
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.fabClearance),
                children: [for (final c in list) CountdownCard(c: c, onTap: () => editCountdown(context, c))],
              ),
      ),
    );
  }
}

/// Thẻ đếm ngược (dùng ở danh sách và trên Hôm nay).
class CountdownCard extends StatelessWidget {
  const CountdownCard({super.key, required this.c, this.onTap, this.dense = false});
  final Countdown c;
  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final now = context.select<AppState, DateTime>((s) => s.now);
    final n = c.daysLeft(now);
    final next = c.nextDate(now);
    final years = c.yearsAt(now);
    final colors = context.colors;
    final big = n > 0 ? '$n' : (n == 0 ? 'Hôm nay' : '${-n}');
    return Padding(
      padding: EdgeInsets.symmetric(vertical: dense ? 2 : Gap.xs),
      child: Material(
        color: n == 0 ? colors.primaryContainer : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(
            color: n == 0
                ? colors.primary.withValues(alpha: .35)
                : colors.outlineVariant.withValues(alpha: context.isDark ? .45 : .5),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Semantics(
            label: '${c.name}, ${daysLeftLabel(n)}, ngày ${formatShortDate(next)}',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.all(Gap.md),
              child: Row(children: [
                CircleAvatar(
                  backgroundColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                  child: Icon(iconNamed(c.icon)),
                ),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleMedium),
                    Text(
                      [
                        formatLongDate(next),
                        if (c.lunar) 'âm ${c.day}/${c.month}',
                        if (years != null) '$years tuổi / năm',
                      ].join(' · '),
                      style: context.text.bodySmall?.copyWith(color: context.status.subtle),
                    ),
                  ]),
                ),
                const SizedBox(width: Gap.sm),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(big, style: (n == 0 ? context.text.titleMedium : context.text.headlineSmall)?.copyWith(fontWeight: FontWeight.w700)),
                  if (n != 0) Text(n > 0 ? 'ngày nữa' : 'ngày trước', style: context.text.labelSmall),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> editCountdown(BuildContext context, Countdown? c) => showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CountdownEditor(initial: c),
    );

class _CountdownEditor extends StatefulWidget {
  const _CountdownEditor({this.initial});
  final Countdown? initial;

  @override
  State<_CountdownEditor> createState() => _CountdownEditorState();
}

class _CountdownEditorState extends State<_CountdownEditor> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late String _icon = widget.initial?.icon ?? 'cake';
  late bool _lunar = widget.initial?.lunar ?? false;
  late bool _leap = widget.initial?.leap ?? false;
  late bool _yearly = widget.initial?.yearly ?? true;
  late int _day = widget.initial?.day ?? DateTime.now().day;
  late int _month = widget.initial?.month ?? DateTime.now().month;
  late int? _year = widget.initial?.year;
  late final Set<int> _remind = {...?widget.initial?.remind};
  late bool _onToday = widget.initial?.onToday ?? true;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Countdown _build() => Countdown(
        id: widget.initial?.id,
        name: _name.text.trim(),
        icon: _icon,
        year: _year,
        month: _month,
        day: _day,
        lunar: _lunar,
        leap: _lunar && _leap,
        yearly: _yearly,
        remind: (_remind.toList()..sort()),
        onToday: _onToday,
        createdAt: widget.initial?.createdAt ?? DateTime.now(),
      );

  Future<void> _pickSolar() async {
    final now = DateTime.now();
    final init = DateTime(_year ?? now.year, _month, _day.clamp(1, DateTime(_year ?? now.year, _month + 1, 0).day));
    final d = await showDatePicker(context: context, initialDate: init, firstDate: DateTime(1900), lastDate: DateTime(now.year + 20));
    if (d == null) return;
    setState(() {
      _day = d.day;
      _month = d.month;
      _year = d.year;
    });
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Hãy đặt tên sự kiện');
      return;
    }
    if (!_yearly && _year == null) {
      setState(() => _error = 'Sự kiện một lần cần có năm');
      return;
    }
    if (_lunar && !_yearly && lunarToSolar(_day, _month, _year!, leap: _leap) == null) {
      setState(() => _error = 'Năm $_year không có ngày âm này${_leap ? ' (tháng nhuận)' : ''}.');
      return;
    }
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      final saved = await context.read<AppState>().saveCountdown(_build());
      nav.pop();
      showMessage(messenger, 'Đã lưu "${saved.name}": ${daysLeftLabel(saved.daysLeft(DateTime.now())).toLowerCase()}.');
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      showMessage(messenger, friendlyError('lưu sự kiện', e), error: true);
    }
  }

  Future<void> _delete() async {
    final c = widget.initial!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xoá "${c.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final nav = Navigator.of(context);
    await context.read<AppState>().deleteCountdown(c);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final preview = _name.text.trim().isEmpty && _yearly == false && _year == null ? null : _safePreview();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.initial == null ? 'Sự kiện mới' : 'Sửa sự kiện', style: context.text.titleLarge),
          const SizedBox(height: Gap.sm),
          TextField(
            controller: _name,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Tên', hintText: 'Ví dụ: Sinh nhật mẹ', errorText: _error),
            onChanged: (_) => setState(() => _error = null),
          ),
          Wrap(spacing: Gap.sm, children: [
            for (final i in countdownIcons)
              ChoiceChip(
                label: Icon(iconNamed(i), size: 20, semanticLabel: i),
                selected: _icon == i,
                onSelected: (_) => setState(() => _icon = i),
              ),
          ]),
          const SizedBox(height: Gap.md),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Dương lịch')),
              ButtonSegment(value: true, label: Text('Âm lịch')),
            ],
            selected: {_lunar},
            onSelectionChanged: (v) => setState(() {
              // Đổi loại lịch: quy đổi ngày đang chọn để không lệch.
              final y = _year ?? DateTime.now().year;
              if (v.first && !_lunar) {
                final l = solarToLunar(DateTime(y, _month, _day.clamp(1, DateTime(y, _month + 1, 0).day)));
                _day = l.day;
                _month = l.month;
                _leap = l.leap;
                if (_year != null) _year = l.year;
              } else if (!v.first && _lunar) {
                final s = lunarAnniversary(_day, _month, y, leap: _leap);
                _day = s.day;
                _month = s.month;
                if (_year != null) _year = s.year;
              }
              _lunar = v.first;
            }),
          ),
          const SizedBox(height: Gap.sm),
          if (!_lunar)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_rounded),
              title: Text('$_day/$_month${_year == null ? '' : '/$_year'}'),
              subtitle: const Text('Chạm để chọn ngày'),
              onTap: _pickSolar,
            )
          else
            Wrap(spacing: Gap.sm, runSpacing: Gap.xs, crossAxisAlignment: WrapCrossAlignment.center, children: [
              DropdownMenu<int>(
                label: const Text('Ngày'),
                width: 110,
                initialSelection: _day,
                dropdownMenuEntries: [for (var d = 1; d <= 30; d++) DropdownMenuEntry(value: d, label: '$d')],
                onSelected: (v) => setState(() => _day = v ?? _day),
              ),
              DropdownMenu<int>(
                label: const Text('Tháng'),
                width: 120,
                initialSelection: _month,
                dropdownMenuEntries: [for (var m = 1; m <= 12; m++) DropdownMenuEntry(value: m, label: 'Tháng $m')],
                onSelected: (v) => setState(() => _month = v ?? _month),
              ),
              FilterChip(label: const Text('Tháng nhuận'), selected: _leap, onSelected: (v) => setState(() => _leap = v)),
            ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Lặp lại hằng năm'),
            subtitle: const Text('Sinh nhật, ngày giỗ, kỷ niệm'),
            value: _yearly,
            onChanged: (v) => setState(() => _yearly = v),
          ),
          if (_lunar || _yearly)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_month_rounded),
              title: Text(_year == null ? 'Năm gốc: không đặt' : 'Năm gốc: $_year${_lunar ? ' (${canChiYear(_year!)})' : ''}'),
              subtitle: Text(_yearly ? 'Không bắt buộc. Có năm thì hiện số tuổi / số năm.' : 'Bắt buộc với sự kiện một lần'),
              trailing: _year == null
                  ? const Icon(Icons.chevron_right_rounded)
                  : IconButton(tooltip: 'Bỏ năm', icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _year = null)),
              onTap: () async {
                final y = await _pickYear(context, _year ?? DateTime.now().year);
                if (y != null) setState(() => _year = y);
              },
            ),
          const SizedBox(height: Gap.xs),
          Text('Nhắc trước (8 giờ sáng)', style: context.text.labelLarge),
          Wrap(spacing: Gap.sm, children: [
            for (final (d, label) in const [(1, '1 ngày'), (7, '1 tuần')])
              FilterChip(
                label: Text(label),
                selected: _remind.contains(d),
                onSelected: (v) => setState(() => v ? _remind.add(d) : _remind.remove(d)),
              ),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hiện trên Hôm nay'),
            value: _onToday,
            onChanged: (v) => setState(() => _onToday = v),
          ),
          if (preview != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: InfoBanner(tone: Tone.info, icon: Icons.info_outline_rounded, text: preview),
            ),
          Row(children: [
            if (widget.initial != null)
              TextButton.icon(onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded), label: const Text('Xoá')),
            const Spacer(),
            FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Đang lưu…' : 'Lưu')),
          ]),
        ]),
      ),
    );
  }

  String? _safePreview() {
    try {
      final c = _build();
      if (!c.yearly && c.year == null) return null;
      final now = DateTime.now();
      final d = c.nextDate(now);
      return 'Lần tới: ${formatLongDate(d)} ${d.year} (${daysLeftLabel(c.daysLeft(now)).toLowerCase()}).';
    } catch (_) {
      return null;
    }
  }
}

Future<int?> _pickYear(BuildContext context, int initial) {
  final now = DateTime.now().year;
  return showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Chọn năm'),
      content: SizedBox(
        width: 300,
        height: 320,
        child: YearPicker(
          firstDate: DateTime(1900),
          lastDate: DateTime(now + 20),
          selectedDate: DateTime(initial),
          onChanged: (d) => Navigator.pop(ctx, d.year),
        ),
      ),
    ),
  );
}
