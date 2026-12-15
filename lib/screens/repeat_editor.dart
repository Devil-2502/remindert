import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../ui/theme.dart';

/// Bảng chọn lịch lặp: kiểu lặp, mỗi N ngày/tuần/tháng, các thứ trong tuần,
/// ngày kết thúc hoặc số lần. [anchor] là hạn của việc (mốc gốc của lịch).
Future<RepeatRule?> showRepeatEditor(BuildContext context, RepeatRule initial, DateTime anchor) {
  return showModalBottomSheet<RepeatRule>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _RepeatEditor(initial: initial, anchor: anchor),
  );
}

enum _End { never, until, count }

class _RepeatEditor extends StatefulWidget {
  const _RepeatEditor({required this.initial, required this.anchor});
  final RepeatRule initial;
  final DateTime anchor;

  @override
  State<_RepeatEditor> createState() => _RepeatEditorState();
}

class _RepeatEditorState extends State<_RepeatEditor> {
  late RepeatRule _rule = widget.initial;
  late _End _end = widget.initial.until != null
      ? _End.until
      : (widget.initial.count != null ? _End.count : _End.never);

  String get _unit => switch (_rule.kind) {
        Repeat.daily => 'ngày',
        Repeat.weekly => 'tuần',
        Repeat.monthly => 'tháng',
        Repeat.none => '',
      };

  void _setEnd(_End e) {
    setState(() {
      _end = e;
      final a = widget.anchor;
      _rule = switch (e) {
        _End.never => _rule.copyWith(clearUntil: true, clearCount: true),
        _End.until => _rule.copyWith(
            until: _rule.until ?? DateTime(a.year, a.month + 1, a.day), clearCount: true),
        _End.count => _rule.copyWith(count: _rule.count ?? 10, clearUntil: true),
      };
    });
  }

  Future<void> _pickUntil() async {
    final a = widget.anchor;
    final d = await showDatePicker(
      context: context,
      initialDate: _rule.until ?? DateTime(a.year, a.month + 1, a.day),
      firstDate: DateTime(a.year, a.month, a.day),
      lastDate: DateTime(a.year + 10),
      helpText: 'Lặp đến ngày',
    );
    if (d != null) setState(() => _rule = _rule.copyWith(until: d));
  }

  Widget _stepper({required String label, required int value, required int min, required int max,
      required ValueChanged<int> onChanged, required String unit}) {
    return Row(children: [
      Expanded(child: Text(label, style: context.text.bodyLarge)),
      IconButton.filledTonal(
        tooltip: 'Giảm',
        onPressed: value > min ? () => onChanged(value - 1) : null,
        icon: const Icon(Icons.remove_rounded),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48),
        child: Semantics(
          liveRegion: true,
          label: '$value $unit',
          excludeSemantics: true,
          child: Text('$value', textAlign: TextAlign.center, style: context.text.titleMedium),
        ),
      ),
      IconButton.filledTonal(
        tooltip: 'Tăng',
        onPressed: value < max ? () => onChanged(value + 1) : null,
        icon: const Icon(Icons.add_rounded),
      ),
      const SizedBox(width: Gap.xs),
      Text(unit),
    ]);
  }

  /// 5.3: các kiểu hằng tháng theo hạn của việc: cùng ngày, thứ N của tháng,
  /// thứ cuối cùng (nếu hạn rơi vào tuần cuối), ngày cuối tháng.
  static List<(int, String)> _monthlyChoices(DateTime a) {
    final nth = (a.day - 1) ~/ 7 + 1;
    final lastDay = DateTime(a.year, a.month + 1, 0).day;
    final wd = weekdayLong[a.weekday - 1];
    return [
      (0, 'Ngày ${a.day}'),
      if (nth <= 4) (monthlyNth(nth, a.weekday), '$wd ${nthNames[nth]}'),
      if (a.day + 7 > lastDay) (monthlyNth(5, a.weekday), '$wd cuối cùng'),
      (monthlyLastDay, 'Ngày cuối tháng'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.anchor;
    final mask = _rule.maskFor(a);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Lặp lại', style: context.text.titleLarge),
          const SizedBox(height: Gap.md),
          Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
            for (final k in Repeat.values)
              ChoiceChip(
                label: Text(repeatLabels[k]!),
                selected: _rule.kind == k,
                onSelected: (_) => setState(() {
                  _rule = k == Repeat.none
                      ? RepeatRule.none
                      : _rule.copyWith(kind: k, weekdays: k == _rule.kind ? _rule.weekdays : 0);
                  if (k == Repeat.none) _end = _End.never;
                }),
              ),
          ]),
          if (_rule.repeats) ...[
            const SizedBox(height: Gap.lg),
            _stepper(
              label: 'Mỗi',
              value: _rule.interval,
              min: 1,
              max: 99,
              unit: _unit,
              onChanged: (v) => setState(() => _rule = _rule.copyWith(interval: v)),
            ),
          ],
          if (_rule.kind == Repeat.weekly) ...[
            const SizedBox(height: Gap.lg),
            Text('Vào các thứ', style: context.text.titleSmall),
            const SizedBox(height: Gap.sm),
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(weekdayShort[d - 1]),
                  tooltip: weekdayLong[d - 1],
                  selected: mask & weekdayBit(d) != 0,
                  showCheckmark: false,
                  onSelected: (on) => setState(() {
                    var m = on ? mask | weekdayBit(d) : mask & ~weekdayBit(d);
                    if (m == 0) m = weekdayBit(a.weekday); // Luôn có ít nhất một ngày.
                    _rule = _rule.copyWith(weekdays: m);
                  }),
                ),
            ]),
            const SizedBox(height: Gap.sm),
            Wrap(spacing: Gap.sm, children: [
              ActionChip(
                label: const Text('Ngày làm việc (T2–T6)'),
                onPressed: () => setState(() => _rule = _rule.copyWith(weekdays: workdaysMask)),
              ),
              ActionChip(
                label: const Text('Cuối tuần'),
                onPressed: () => setState(() => _rule = _rule.copyWith(weekdays: weekdayBit(6) | weekdayBit(7))),
              ),
            ]),
          ],
          if (_rule.kind == Repeat.monthly) ...[
            const SizedBox(height: Gap.lg),
            Text('Vào ngày', style: context.text.titleSmall),
            const SizedBox(height: Gap.sm),
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              for (final (w, label) in _monthlyChoices(a))
                ChoiceChip(
                  label: Text(label),
                  selected: _rule.weekdays == w,
                  onSelected: (_) => setState(() => _rule = _rule.copyWith(weekdays: w)),
                ),
            ]),
          ],
          if (_rule.repeats) ...[
            const SizedBox(height: Gap.lg),
            Text('Kết thúc', style: context.text.titleSmall),
            const SizedBox(height: Gap.sm),
            Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              ChoiceChip(label: const Text('Không kết thúc'), selected: _end == _End.never, onSelected: (_) => _setEnd(_End.never)),
              ChoiceChip(label: const Text('Đến ngày'), selected: _end == _End.until, onSelected: (_) => _setEnd(_End.until)),
              ChoiceChip(label: const Text('Sau số lần'), selected: _end == _End.count, onSelected: (_) => _setEnd(_End.count)),
            ]),
            if (_end == _End.until && _rule.until != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_busy_rounded),
                title: Text('Đến hết ngày ${_rule.until!.day}/${_rule.until!.month}/${_rule.until!.year}'),
                trailing: const Icon(Icons.edit_rounded),
                onTap: _pickUntil,
              ),
            if (_end == _End.count)
              Padding(
                padding: const EdgeInsets.only(top: Gap.sm),
                child: _stepper(
                  label: 'Tổng số lần',
                  value: _rule.count ?? 10,
                  min: 1,
                  max: 999,
                  unit: 'lần',
                  onChanged: (v) => setState(() => _rule = _rule.copyWith(count: v)),
                ),
              ),
          ],
          const SizedBox(height: Gap.lg),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Gap.md),
            decoration: BoxDecoration(
              color: context.colors.secondaryContainer,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Text(
              _rule.repeats ? 'Sẽ ${_rule.describe(a)}.' : 'Việc chỉ diễn ra một lần.',
              style: context.text.bodyMedium?.copyWith(color: context.colors.onSecondaryContainer),
            ),
          ),
          const SizedBox(height: Gap.lg),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ'))),
            const SizedBox(width: Gap.md),
            Expanded(
                child: FilledButton(onPressed: () => Navigator.pop(context, _rule), child: const Text('Xong'))),
          ]),
        ]),
      ),
    );
  }
}
