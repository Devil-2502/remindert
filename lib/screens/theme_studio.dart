import 'dart:math';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ui/color_picker.dart';
import '../ui/custom_theme.dart';
import '../ui/fonts.dart';
import '../ui/theme.dart';
import '../ui/theme_preview.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'pick_color.dart';

/// 5.4: mở màn tạo / sửa "Chủ đề của tôi". [theme] null = tạo mới từ chủ đề đang dùng.
/// [isNew] mặc định: tạo mới khi không truyền [theme]; mẫu có sẵn truyền theme + isNew.
Future<void> openThemeStudio(BuildContext context, {CustomTheme? theme, bool? isNew}) {
  final state = context.read<AppState>();
  final start = theme ??
      CustomTheme.fromPalette(state.palette, id: state.newCustomThemeId(), name: 'Chủ đề ${state.customThemes.length + 1}');
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => ThemeStudio(initial: start, isNew: isNew ?? theme == null),
  ));
}

class ThemeStudio extends StatefulWidget {
  const ThemeStudio({super.key, required this.initial, this.isNew = true});
  final CustomTheme initial;
  final bool isNew;

  @override
  State<ThemeStudio> createState() => _ThemeStudioState();
}

class _ThemeStudioState extends State<ThemeStudio> {
  late CustomTheme _t = widget.initial;
  late final _name = TextEditingController(text: widget.initial.name);

  /// Tự tạo bản tối mỗi khi đổi màu bản sáng (tắt khi người dùng tự chọn màu tối).
  bool _autoDark = true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(String title, Color current, CustomTheme Function(Color) apply, {List<int> presets = presetColors}) async {
    final c = await pickColor(context, initial: current, title: title, presets: presets);
    if (c == null || !mounted) return;
    setState(() => _t = apply(c));
  }

  /// Ô màu. [c] null = "Tự động" (màu thẻ chưa chọn); [onReset] hiện nút về tự động.
  Widget _swatch(String label, Color? c, VoidCallback onTap, {VoidCallback? onReset, String? hint}) {
    final shown = c ?? context.colors.surfaceContainerLow;
    return Semantics(
      button: true,
      label: '$label, ${c == null ? 'tự động' : hexOf(c)}. Chạm để đổi',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Gap.sm),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: shown,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.outlineVariant),
              ),
              child: c == null ? Icon(Icons.auto_awesome_rounded, size: 18, color: context.status.subtle) : null,
            ),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: context.text.bodyLarge),
                if (hint != null) Text(hint, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
              ]),
            ),
            Text(c == null ? 'Tự động' : hexOf(c), style: context.text.labelMedium?.copyWith(color: context.status.subtle)),
            if (onReset != null && c != null)
              IconButton(
                tooltip: 'Về tự động',
                onPressed: onReset,
                icon: const Icon(Icons.restart_alt_rounded, size: 20),
              )
            else ...[
              const SizedBox(width: Gap.xs),
              const Icon(Icons.edit_rounded, size: 18),
            ],
          ]),
        ),
      ),
    );
  }

  /// Ba màu nhấn hợp với màu chính: bổ túc, lân cận, bộ ba.
  Widget _accentIdeas(CustomTheme Function(CustomTheme) light) {
    final h = HSLColor.fromColor(_t.primary);
    final ideas = [
      ('Bổ túc', (h.hue + 180) % 360),
      ('Lân cận', (h.hue + 40) % 360),
      ('Bộ ba', (h.hue + 120) % 360),
    ];
    return Padding(
      padding: const EdgeInsets.only(left: 52, bottom: Gap.xs),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: Gap.xs, runSpacing: Gap.xs, children: [
        Text('Hợp với màu chính:', style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
        for (final (name, hue) in ideas)
          Builder(builder: (context) {
            final c = Color(HSLColor.fromAHSL(1, hue, h.saturation.clamp(.45, .8), .46).toColor().toARGB32());
            return ActionChip(
              avatar: CircleAvatar(radius: 9, backgroundColor: c),
              label: Text(name),
              onPressed: () => setState(() => _t = light(_t.copyWith(accent: c))),
            );
          }),
      ]),
    );
  }

  /// Phối ngẫu nhiên một bộ màu dễ đọc (giữ tên và màu hoàn thành).
  void _shuffle() {
    final r = Random();
    CustomTheme t = _t;
    for (var attempt = 0; attempt < 30; attempt++) {
      final hue = r.nextDouble() * 360;
      final sat = .45 + r.nextDouble() * .3;
      var l = .40;
      final accentHue = (hue + 140 + r.nextDouble() * 80) % 360;
      for (; l >= .22; l -= .03) {
        t = CustomTheme.derive(
          id: _t.id,
          name: _t.name,
          primary: Color(HSLColor.fromAHSL(1, hue, sat, l).toColor().toARGB32()),
          accent: Color(HSLColor.fromAHSL(1, accentHue, .6, .48).toColor().toARGB32()),
          background: Color(HSLColor.fromAHSL(1, hue, .45, .97).toColor().toARGB32()),
          mint: _t.mint,
          card: r.nextBool() ? Color(HSLColor.fromAHSL(1, hue, .6, .993).toColor().toARGB32()) : null,
        );
        if (t.warnings.isEmpty) break;
      }
      if (t.warnings.isEmpty) break;
    }
    setState(() {
      _autoDark = true;
      _t = t;
    });
  }

  /// Dùng màu của một mẫu (giữ tên đang đặt).
  void _applyTemplate(CustomTheme tpl) => setState(() {
        _autoDark = true;
        _t = tpl.copyWith(id: _t.id, name: _t.name);
      });

  Future<void> _save() async {
    final name = _name.text.trim();
    final t = _t.copyWith(name: name.isEmpty ? 'Chủ đề của tôi' : name);
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await context.read<AppState>().saveCustomTheme(t);
    nav.pop();
    showMessage(messenger, 'Đã lưu và dùng chủ đề "${t.name}".');
  }

  Future<void> _share() async {
    await Clipboard.setData(ClipboardData(text: _t.copyWith(name: _name.text.trim()).shareCode));
    if (mounted) showMessage(ScaffoldMessenger.of(context), 'Đã chép mã chủ đề. Gửi cho bạn bè để họ nhập vào app.');
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Xoá chủ đề này?'),
        content: Text('Chủ đề "${_t.name}" sẽ bị xoá. Nếu đang dùng, app quay về chủ đề Xanh tím.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final nav = Navigator.of(context);
    await context.read<AppState>().deleteCustomTheme(_t.id);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final warnings = _t.warnings;
    CustomTheme light(CustomTheme x) => _autoDark ? x.withDerivedDark() : x;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isNew ? 'Tạo chủ đề' : 'Sửa chủ đề'),
        actions: [
          IconButton(tooltip: 'Phối ngẫu nhiên', onPressed: _shuffle, icon: const Icon(Icons.casino_rounded)),
          IconButton(tooltip: 'Chép mã chia sẻ', onPressed: _share, icon: const Icon(Icons.share_rounded)),
          if (!widget.isNew)
            IconButton(tooltip: 'Xoá chủ đề', onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.fabClearance),
        children: [
          TextField(
            controller: _name,
            maxLength: 30,
            decoration: const InputDecoration(labelText: 'Tên chủ đề'),
          ),
          const SizedBox(height: Gap.sm),
          ThemePreview(palette: _t.copyWith(name: _name.text).toPalette()),
          const SizedBox(height: Gap.md),
          // 5.4.1: bắt đầu nhanh từ một mẫu có sẵn.
          Text('Bắt đầu từ mẫu', style: context.text.titleSmall),
          const SizedBox(height: Gap.xs),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: themeTemplates.length,
              separatorBuilder: (_, _) => const SizedBox(width: Gap.sm),
              itemBuilder: (_, i) => TemplateCard(theme: themeTemplates[i], onTap: () => _applyTemplate(themeTemplates[i])),
            ),
          ),
          const SizedBox(height: Gap.lg),
          Text('Chế độ sáng', style: context.text.titleSmall),
          _swatch('Màu chính', _t.primary, () => _pick('Màu chính', _t.primary, (c) => light(_t.copyWith(primary: c))),
              hint: 'Nút, tab đang chọn, thẻ "Tiếp theo"'),
          _swatch('Màu nhấn', _t.accent, () => _pick('Màu nhấn', _t.accent, (c) => light(_t.copyWith(accent: c))),
              hint: 'Việc quan trọng, đếm ngược'),
          _accentIdeas(light),
          _swatch(
            'Màu hoàn thành',
            _t.mint,
            () => _pick('Màu hoàn thành', _t.mint, (c) => light(_t.copyWith(mint: c)), presets: presetMints),
            hint: 'Dấu tích, việc đã xong',
          ),
          _swatch(
            'Màu nền',
            _t.background,
            () => _pick('Màu nền (sáng)', _t.background, (c) => _t.copyWith(background: c), presets: presetBackgrounds),
          ),
          _swatch(
            'Màu thẻ',
            _t.card,
            () => _pick('Màu thẻ (sáng)', _t.card ?? Colors.white, (c) => light(_t.copyWith(card: c)), presets: presetCards),
            hint: 'Thẻ việc, tấm trượt, ô nhập',
            onReset: () => setState(() => _t = _t.copyWith(clearCard: true, clearCardDark: _autoDark)),
          ),
          const SizedBox(height: Gap.md),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: Gap.sm, children: [
            Text('Chế độ tối', style: context.text.titleSmall),
            TextButton.icon(
              onPressed: () => setState(() {
                _autoDark = true;
                _t = _t.withDerivedDark();
              }),
              icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
              label: const Text('Tự tạo từ bản sáng'),
            ),
          ]),
          _swatch('Màu chính (tối)', _t.primaryDark, () {
            _autoDark = false;
            _pick('Màu chính (tối)', _t.primaryDark, (c) => _t.copyWith(primaryDark: c));
          }),
          _swatch('Màu nhấn (tối)', _t.accentDark, () {
            _autoDark = false;
            _pick('Màu nhấn (tối)', _t.accentDark, (c) => _t.copyWith(accentDark: c));
          }),
          _swatch('Màu hoàn thành (tối)', _t.mintDark, () {
            _autoDark = false;
            _pick('Màu hoàn thành (tối)', _t.mintDark, (c) => _t.copyWith(mintDark: c), presets: presetMints);
          }),
          _swatch('Màu nền (tối)', _t.backgroundDark, () {
            _autoDark = false;
            _pick('Màu nền (tối)', _t.backgroundDark, (c) => _t.copyWith(backgroundDark: c), presets: presetDarkBackgrounds);
          }),
          _swatch(
            'Màu thẻ (tối)',
            _t.cardDark,
            () {
              _autoDark = false;
              _pick('Màu thẻ (tối)', _t.cardDark ?? const Color(0xFF24232B), (c) => _t.copyWith(cardDark: c),
                  presets: presetDarkCards);
            },
            onReset: () => setState(() => _t = _t.copyWith(clearCardDark: true)),
          ),
          const SizedBox(height: Gap.md),
          if (warnings.isEmpty)
            InfoBanner(tone: Tone.success, icon: Icons.check_circle_rounded, text: 'Màu đủ tương phản, chữ dễ đọc.')
          else
            for (final w in warnings)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.xs),
                child: InfoBanner(tone: Tone.warning, icon: Icons.contrast_rounded, text: w),
              ),
          const SizedBox(height: Gap.lg),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Lưu và dùng'),
          ),
        ],
      ),
    );
  }
}

/// 5.4.1: thẻ nhỏ của một mẫu chủ đề: nền, ba chấm màu, tên.
class TemplateCard extends StatelessWidget {
  const TemplateCard({super.key, required this.theme, required this.onTap, this.width = 112});
  final CustomTheme theme;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    Widget dot(Color c) => Container(
          width: 16,
          height: 16,
          margin: const EdgeInsets.only(right: 4),
          decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.black12)),
        );
    return Semantics(
      button: true,
      label: 'Mẫu ${t.name}',
      excludeSemantics: true,
      child: Material(
        color: t.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(color: context.colors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: width,
            child: Padding(
              padding: const EdgeInsets.all(Gap.sm),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Row(children: [dot(t.primary), dot(t.accent), dot(t.mint)]),
                const SizedBox(height: Gap.xs),
                Text(
                  t.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelLarge?.copyWith(color: const Color(0xFF24212E)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// 5.4.1: tấm "Mẫu có sẵn": chọn một mẫu để mở màn tạo chủ đề với màu của mẫu.
Future<void> showThemeTemplates(BuildContext context) async {
  final state = context.read<AppState>();
  final picked = await showModalBottomSheet<CustomTheme>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.xl),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Mẫu có sẵn', style: c.text.titleLarge),
        const SizedBox(height: Gap.xs),
        Text('Chọn một mẫu rồi chỉnh tiếp từng màu theo ý bạn.',
            style: c.text.bodyMedium?.copyWith(color: c.status.subtle)),
        const SizedBox(height: Gap.md),
        LayoutBuilder(builder: (c, box) {
          final w = (box.maxWidth - Gap.sm * 2) / 3;
          return Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
            for (final t in themeTemplates)
              SizedBox(height: 76, child: TemplateCard(theme: t, width: w, onTap: () => Navigator.pop(c, t))),
          ]);
        }),
      ]),
    ),
  );
  if (picked == null || !context.mounted) return;
  await openThemeStudio(context, theme: picked.copyWith(id: state.newCustomThemeId()), isNew: true);
}

/// Hỏi mã chủ đề rồi nhập.
Future<void> importThemeDialog(BuildContext context) async {
  final ctrl = TextEditingController();
  final clip = await Clipboard.getData(Clipboard.kTextPlain);
  if (CustomTheme.looksLikeCode(clip?.text)) ctrl.text = clip!.text!.trim();
  if (!context.mounted) return;
  final code = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Nhập mã chủ đề'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: 3,
        minLines: 1,
        decoration: const InputDecoration(hintText: 'RT2-…'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Huỷ')),
        FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Nhập')),
      ],
    ),
  );
  ctrl.dispose();
  if (code == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final t = await context.read<AppState>().importThemeCode(code);
  showMessage(messenger, t == null ? 'Mã chủ đề không đúng. Kiểm tra lại rồi thử lần nữa.' : 'Đã thêm và dùng chủ đề "${t.name}".',
      error: t == null);
}

/// Phần "Ảnh nền" trong Cài đặt > Giao diện.
class BackgroundSettings extends StatelessWidget {
  const BackgroundSettings({super.key});

  Future<void> _pickImage(BuildContext context) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 88);
      if (x == null) return;
      final ext = x.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      await state.setBackgroundImage(await x.readAsBytes(), ext: ext);
    } catch (e) {
      showMessage(messenger, friendlyError('đặt ảnh nền', e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final has = state.bgImage != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Ảnh nền', style: context.text.bodyLarge),
      Text('Ảnh từ thư viện, phủ màu nền để chữ vẫn dễ đọc',
          style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
      const SizedBox(height: Gap.sm),
      Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
        FilledButton.tonalIcon(
          onPressed: () => _pickImage(context),
          icon: const Icon(Icons.image_rounded),
          label: Text(has ? 'Đổi ảnh' : 'Chọn ảnh'),
        ),
        if (has)
          OutlinedButton.icon(
            onPressed: state.clearBackgroundImage,
            icon: const Icon(Icons.hide_image_rounded),
            label: const Text('Bỏ ảnh nền'),
          ),
      ]),
      if (has) ...[
        const SizedBox(height: Gap.sm),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
          ChoiceChip(
            label: const Text('Chỉ màn Hôm nay'),
            selected: !state.bgAll,
            onSelected: (_) => state.setBackgroundLook(all: false),
          ),
          ChoiceChip(
            label: const Text('Mọi màn'),
            selected: state.bgAll,
            onSelected: (_) => state.setBackgroundLook(all: true),
          ),
        ]),
        const SizedBox(height: Gap.sm),
        Text('Độ phủ màu nền: ${state.bgDim}%', style: context.text.bodyMedium),
        Slider(
          value: state.bgDim.toDouble(),
          max: 85,
          divisions: 17,
          label: '${state.bgDim}%',
          onChanged: (v) => state.setBackgroundLook(dim: v.round()),
        ),
        Text('Độ mờ ảnh: ${state.bgBlur}', style: context.text.bodyMedium),
        Slider(
          value: state.bgBlur.toDouble(),
          max: 20,
          divisions: 20,
          label: '${state.bgBlur}',
          onChanged: (v) => state.setBackgroundLook(blur: v.round()),
        ),
        if (state.bgDim < 25)
          Text('Phủ ít quá thì chữ có thể khó đọc trên ảnh nhiều màu.',
              style: context.text.bodySmall?.copyWith(color: context.status.high)),
      ],
    ]);
  }
}

/// 5.4.1: phần "Phông chữ" trong Cài đặt > Giao diện. Mỗi lựa chọn hiện tên
/// bằng chính phông đó; ô xem trước bên dưới đổi theo phông đang chọn.
class FontSettings extends StatelessWidget {
  const FontSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final cur = state.font;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Phông chữ', style: context.text.bodyLarge),
      Text('Đổi kiểu chữ cho cả app. Mọi phông đều có đủ dấu tiếng Việt và dùng được khi không có mạng',
          style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
      const SizedBox(height: Gap.sm),
      Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
        for (final f in appFonts)
          ChoiceChip(
            label: Text(f.name, style: TextStyle(fontFamily: f.family, fontFamilyFallback: const ['BeVietnamPro'])),
            tooltip: f.note,
            selected: cur.id == f.id,
            onSelected: (_) => state.setFont(f.id),
          ),
      ]),
      const SizedBox(height: Gap.sm),
      FontPreview(font: cur),
    ]);
  }
}

/// Ô xem trước phông: tiêu đề, một việc mẫu có giờ, một dòng ghi chú.
class FontPreview extends StatelessWidget {
  const FontPreview({super.key, required this.font});
  final AppFont font;

  @override
  Widget build(BuildContext context) {
    TextStyle? f(TextStyle? s) => s?.copyWith(fontFamily: font.family, fontFeatures: font.tabular ? null : const []);
    return Semantics(
      label: 'Xem trước phông ${font.name}',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Gap.md),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: context.colors.outlineVariant),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${font.name} · ${font.note}', style: f(context.text.labelMedium)?.copyWith(color: context.status.subtle)),
          const SizedBox(height: Gap.xs),
          Text('Hôm nay mình làm gì nhỉ?', style: f(context.text.titleLarge)),
          const SizedBox(height: Gap.xs),
          Row(children: [
            Icon(Icons.radio_button_unchecked_rounded, size: 20, color: context.colors.primary),
            const SizedBox(width: Gap.sm),
            Expanded(child: Text('Gọi điện cho bà ngoại', style: f(context.text.bodyLarge))),
            Text('19:30', style: f(context.text.labelLarge)?.copyWith(color: context.colors.primary)),
          ]),
          const SizedBox(height: Gap.xs),
          Text('Đường đến trường hôm nay đẹp quá, nhớ mang ô nhé!', style: f(context.text.bodyMedium)),
        ]),
      ),
    );
  }
}
