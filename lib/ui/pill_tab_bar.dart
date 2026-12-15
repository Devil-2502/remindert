import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'decor.dart';
import 'theme.dart';

/// Một tab: biểu tượng nét (chưa chọn), biểu tượng đặc (đang chọn), nhãn.
class PillTab {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  const PillTab(this.icon, this.selectedIcon, this.label);
}

/// 5.1 (phương án A): thanh tab dạng viên thuốc nổi, kính mờ, nút + ở giữa.
///
/// * Tab đang chọn: biểu tượng chuyển sang bản đặc, nhảy nhẹ (tắt khi giảm
///   chuyển động), nhãn đậm màu chủ đạo.
/// * Nút + ở giữa: chạm để thêm; nhấn giữ mở menu nhanh ([onAddLongPress]).
/// * Chữ rất lớn: chỉ hiện biểu tượng (nhãn vẫn đọc được qua TalkBack).
/// * Vùng chạm mỗi tab ≥ 48 × 48.
class PillTabBar extends StatelessWidget {
  const PillTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    this.onAddLongPress,
    this.addTooltip = 'Thêm mới',
    this.addIcon = Icons.add_rounded,
  });

  final List<PillTab> tabs;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final VoidCallback? onAddLongPress;
  final String addTooltip;
  final IconData addIcon;

  static const fabSize = 60.0;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final half = tabs.length ~/ 2;
    Widget tab(int i) => Expanded(child: _TabButton(tab: tabs[i], selected: i == selected, showLabel: !big, onTap: () => onSelect(i)));
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: Gap.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Gap.lg),
        child: SizedBox(
          height: 72,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Positioned.fill(
              top: 6,
              child: Glass(
                radius: Radii.xl + 4,
                padding: const EdgeInsets.symmetric(horizontal: Gap.xs),
                child: Row(children: [
                  for (var i = 0; i < half; i++) tab(i),
                  const SizedBox(width: fabSize + Gap.sm),
                  for (var i = half; i < tabs.length; i++) tab(i),
                ]),
              ),
            ),
            Positioned(
              top: -10,
              child: _AddButton(onTap: onAdd, onLongPress: onAddLongPress, tooltip: addTooltip, icon: addIcon),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.tab, required this.selected, required this.showLabel, required this.onTap});
  final PillTab tab;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = selected ? c.primary : c.onSurfaceVariant;
    return Semantics(
      selected: selected,
      button: true,
      label: tab.label,
      excludeSemantics: true,
      child: Tooltip(
        message: tab.label,
        excludeFromSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.lg),
          onTap: () {
            if (!selected) HapticFeedback.selectionClick();
            onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56, minWidth: 48),
            child: AnimatedContainer(
              duration: context.motion(const Duration(milliseconds: 240)),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: selected ? c.primaryContainer.withValues(alpha: context.isDark ? .42 : .62) : Colors.transparent,
                borderRadius: BorderRadius.circular(Radii.lg),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                // Nhảy nhẹ khi được chọn (chuyển động tắt được).
                TweenAnimationBuilder<double>(
                  key: ValueKey(selected),
                  tween: Tween(begin: selected ? .78 : 1, end: 1),
                  duration: context.motion(const Duration(milliseconds: 320)),
                  curve: Curves.elasticOut,
                  builder: (_, s, child) => Transform.scale(scale: s, child: child),
                  child: Icon(selected ? tab.selectedIcon : tab.icon, color: color, size: 23),
                ),
                if (showLabel) ...[
                  const SizedBox(height: 1),
                  Text(
                    tab.label,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: context.text.labelSmall?.copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatefulWidget {
  const _AddButton({required this.onTap, required this.tooltip, required this.icon, this.onLongPress});
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String tooltip;
  final IconData icon;

  @override
  State<_AddButton> createState() => _AddButtonState();
}

class _AddButtonState extends State<_AddButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final dur = context.motion(const Duration(milliseconds: 160));
    return Semantics(
      button: true,
      label: widget.tooltip,
      hint: widget.onLongPress == null ? null : 'Nhấn giữ để chọn: việc, ghi chú, đếm ngược, giọng nói',
      excludeSemantics: true,
      onLongPress: widget.onLongPress,
      child: Tooltip(
        message: widget.tooltip,
        excludeFromSemantics: true,
        child: GestureDetector(
          onLongPress: widget.onLongPress == null
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  widget.onLongPress!();
                },
          child: AnimatedScale(
            scale: _pressed ? 0.92 : 1.0,
            duration: dur,
            curve: Curves.easeOutCubic,
            child: Material(
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              elevation: 0,
              color: Colors.transparent,
              child: Ink(
                width: PillTabBar.fabSize,
                height: PillTabBar.fabSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c.primary, Color.lerp(c.primary, context.brand.accent, .4)!],
                  ),
                  boxShadow: dark
                      ? null
                      : [BoxShadow(color: c.primary.withValues(alpha: .32), blurRadius: 16, offset: const Offset(0, 6))],
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onHighlightChanged: (v) {
                    if (_pressed != v) setState(() => _pressed = v);
                  },
                  onTap: () {
                    HapticFeedback.lightImpact();
                    widget.onTap();
                  },
                  child: AnimatedRotation(
                    turns: _pressed && widget.icon == Icons.add_rounded ? 0.125 : 0.0,
                    duration: dur,
                    curve: Curves.easeOutCubic,
                    child: Icon(widget.icon, color: c.onPrimary, size: 30),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
