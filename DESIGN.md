# DESIGN.md — ReminderT (v5.1)

## Design Direction
- **Mode**: Operate (mobile productivity tool — scanability, native Material 3 clarity, warmth, and low cognitive load).
- **Voice**: Warm, friendly, calm; brand character lives in custom vector companions (`Mầm`, `Bé mèo`, `Gấu trúc`), soft tonal surfaces, and gentle Vietnamese microcopy.

## Tokens (`lib/ui/theme.dart`)
- **Typography**: `BeVietnamPro` (Regular 400, Medium 500, SemiBold 600, Bold 700) with `FontFeature.tabularFigures()` across the Material 2021 type scale so times and countdowns never jitter.
- **Color System**:
  - 5 user-selectable `themeSeeds`: Xanh tím (`0xFF5B4BDB`), Xanh dương (`0xFF2457C5`), Mint (`0xFF13987A`), Đào (`0xFFD8643C`), Lavender (`0xFF8A6FE8`), plus optional seasonal accents (`Season`).
  - `Brand` extension: `mint`, `mintSoft`, `accent`, `accentSoft`, `leaf`, `headerTop`, `season`.
  - `StatusColors` extension: `done`, `snoozed`, `high`, `subtle` (dedicated light & dark values with WCAG contrast).
  - Surfaces: warm cream-tinted light surfaces; warm charcoal dark surfaces (`#16151B` → `#45434F`, never pure black).
- **Spacing (`Gap`)**: 4pt grid (`xs: 4`, `sm: 8`, `md: 12`, `lg: 16`, `xl: 24`, `page: 16`, `fabClearance: 132`).
- **Radii (`Radii`)**: `sm: 10`, `md: 14`, `button: 16`, `lg: 22`, `xl: 28`.
- **Density (`Density`)**: `comfortable` (`tilePad: 8, tileGap: 4`) and `dense` (`tilePad: 2, tileGap: 2`), always preserving 48×48 touch targets.
- **Motion (`Motion`)**: `fast: 150ms`, `normal: 220ms`, `slow: 350ms`, `enter: easeOutCubic`, `bounce: easeOutBack`. All animations route through `context.motion(...)` / `context.sheetMotion` and collapse to `Duration.zero` when `reduceMotion` or user `effects == false`.

## Navigation & Adaptivity
- **Compact (`width < 600px`)**: Floating glass `PillTabBar` (`lib/ui/pill_tab_bar.dart`) with centered `+` button (tap: quick add; long-press: quick menu) and `extendBody: true`.
- **Expanded (`width >= 600px`)**: Left `NavigationRail` with top `+` FAB (long-press: quick menu) and `extendBody: false`; Calendar Week view switches to multi-column hourly grid (`weekGridMinWidth = 600.0`).
- **Large Text (`textScale >= 1.4`)**: `PillTabBar` hides tab labels (retaining Semantics/Tooltips); `NavigationRail` switches to `NavigationRailLabelType.none`; extended FABs (`HabitsScreen`, `ListsScreen`, `ListDetail`, `CountdownScreen`) collapse to icon-only; horizontal chip rows use `SingleChildScrollView` + `Row` without fixed heights.
