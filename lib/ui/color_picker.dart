import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'color_library.dart';
import 'custom_theme.dart';
import 'theme.dart';

/// 5.4: bảng chọn màu. 5.4.1: ba mục "Gợi ý" (màu vừa dùng + gợi ý),
/// "Kho màu" (khoảng 140 màu theo nhóm) và "Tự pha" (thanh Sắc / Độ đậm /
/// Độ sáng, ô nhập mã #RRGGBB); dải đậm nhạt của màu đang chọn luôn ở trên.
/// Trả về màu đã chọn hoặc null nếu đóng.
Future<Color?> showColorPicker(
  BuildContext context, {
  required Color initial,
  String title = 'Chọn màu',
  List<int> presets = presetColors,
  List<Color> recent = const [],
}) {
  return showModalBottomSheet<Color>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => ColorPickerSheet(initial: initial, title: title, presets: presets, recent: recent),
  );
}

String hexOf(Color c) => '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

Color? parseHex(String s) {
  var t = s.trim().replaceAll('#', '');
  if (t.length == 3) t = t.split('').map((e) => '$e$e').join();
  if (t.length != 6) return null;
  final v = int.tryParse(t, radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

class ColorPickerSheet extends StatefulWidget {
  const ColorPickerSheet({
    super.key,
    required this.initial,
    required this.title,
    this.presets = presetColors,
    this.recent = const [],
  });
  final Color initial;
  final String title;
  final List<int> presets;
  final List<Color> recent;

  @override
  State<ColorPickerSheet> createState() => _ColorPickerSheetState();
}

class _ColorPickerSheetState extends State<ColorPickerSheet> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final _hex = TextEditingController(text: hexOf(widget.initial));

  /// 0 = Gợi ý, 1 = Kho màu, 2 = Tự pha.
  int _tab = 0;
  int _family = 0;

  Color get _color => Color(_hsv.toColor().toARGB32());

  void _set(HSVColor h, {bool updateHex = true}) {
    setState(() => _hsv = h);
    if (updateHex) _hex.text = hexOf(h.toColor());
  }

  void _setColor(Color c) => _set(HSVColor.fromColor(c));

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  Widget _slider(String label, double value, double max, ValueChanged<double> onChanged, List<Color> track) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: context.text.labelLarge),
      SizedBox(
        height: 40,
        child: Stack(alignment: Alignment.center, children: [
          Positioned(
            left: 24,
            right: 24,
            height: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                gradient: LinearGradient(colors: track),
              ),
            ),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: Colors.transparent,
              inactiveTrackColor: Colors.transparent,
              thumbColor: Colors.white,
              overlayColor: context.colors.primary.withValues(alpha: .12),
            ),
            child: Slider(value: value, max: max, label: label, onChanged: onChanged),
          ),
        ]),
      ),
    ]);
  }

  /// Một ô màu tròn 44dp (vùng chạm), dấu tích khi đang chọn.
  Widget _dot(Color c, {double size = 32, String? label}) {
    final selected = _color.toARGB32() == c.toARGB32();
    return Semantics(
      label: label ?? 'Màu ${hexOf(c)}',
      button: true,
      selected: selected,
      child: InkResponse(
        onTap: () => _setColor(c),
        radius: 24,
        child: SizedBox.square(
          dimension: 44,
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? context.colors.onSurface : context.colors.outlineVariant,
                  width: selected ? 2 : 1,
                ),
              ),
              child: selected
                  ? Icon(Icons.check_rounded, size: 18, color: c.computeLuminance() > .5 ? Colors.black : Colors.white)
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _dots(Iterable<Color> colors) =>
      Wrap(spacing: 0, runSpacing: 0, children: [for (final c in colors) _dot(c)]);

  Widget _label(String s) => Padding(
        padding: const EdgeInsets.only(top: Gap.sm, bottom: Gap.xs),
        child: Text(s, style: context.text.labelLarge?.copyWith(color: context.status.subtle)),
      );

  Widget _suggestions() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.recent.isNotEmpty) ...[
          _label('Màu vừa dùng'),
          _dots(widget.recent),
        ],
        _label('Gợi ý'),
        _dots(widget.presets.map(Color.new)),
      ]);

  Widget _library() {
    final fam = colorFamilies[_family];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: Gap.xs),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var i = 0; i < colorFamilies.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: Gap.xs),
              child: ChoiceChip(
                label: Text(colorFamilies[i].name),
                selected: _family == i,
                onSelected: (_) => setState(() => _family = i),
              ),
            ),
        ]),
      ),
      const SizedBox(height: Gap.xs),
      _dots(fam.colors.map(Color.new)),
    ]);
  }

  Widget _mixer() {
    final h = _hsv;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: Gap.sm),
      _slider('Sắc màu', h.hue, 360, (v) => _set(h.withHue(v)), [
        for (var i = 0; i <= 6; i++) HSVColor.fromAHSV(1, i * 60.0 % 360, 1, 1).toColor(),
      ]),
      _slider('Độ đậm', h.saturation, 1, (v) => _set(h.withSaturation(v)),
          [h.withSaturation(0).toColor(), h.withSaturation(1).toColor()]),
      _slider('Độ sáng', h.value, 1, (v) => _set(h.withValue(v)), [Colors.black, h.withValue(1).toColor()]),
      const SizedBox(height: Gap.sm),
      TextField(
        controller: _hex,
        decoration: const InputDecoration(labelText: 'Mã màu', hintText: '#5B4BDB'),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[#0-9a-fA-F]')), LengthLimitingTextInputFormatter(7)],
        onChanged: (s) {
          final c = parseHex(s);
          if (c != null) _set(HSVColor.fromColor(c), updateHex: false);
        },
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final before = Color(widget.initial.toARGB32());
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(child: Text(widget.title, style: context.text.titleLarge)),
            // Trước (trái) và sau (phải) để so.
            Semantics(
              label: 'Màu cũ ${hexOf(before)}, màu đang chọn ${hexOf(_color)}',
              child: Container(
                width: 72,
                height: 40,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: context.colors.outlineVariant),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: ColoredBox(color: before)),
                  Expanded(child: ColoredBox(color: _color)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: Gap.xs),
          Text('${hexOf(_color)} · chạm một ô để chọn', style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
          _label('Đậm nhạt của màu này'),
          Row(children: [
            for (final c in shadesOf(_color))
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Sắc độ ${hexOf(c)}',
                  child: InkWell(
                    onTap: () => _setColor(c),
                    child: Container(height: 36, color: c),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: Gap.md),
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 0, label: Text('Gợi ý')),
              ButtonSegment(value: 1, label: Text('Kho màu')),
              ButtonSegment(value: 2, label: Text('Tự pha')),
            ],
            selected: {_tab},
            onSelectionChanged: (v) => setState(() => _tab = v.first),
          ),
          // Giữ chiều cao gần như cố định để đổi mục không làm tấm trượt nhảy lên xuống.
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 290),
            child: Align(
              alignment: Alignment.topCenter,
              child: switch (_tab) {
                0 => _suggestions(),
                1 => _library(),
                _ => _mixer(),
              },
            ),
          ),
          const SizedBox(height: Gap.lg),
          Row(children: [
            Expanded(
              child: OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: FilledButton(onPressed: () => Navigator.pop(context, _color), child: const Text('Chọn')),
            ),
          ]),
        ]),
      ),
    );
  }
}
