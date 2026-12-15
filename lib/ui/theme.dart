import 'package:material_ui/material_ui.dart';

import 'palette.dart';
export 'palette.dart' show AppPalette, Season;

/// Hệ thống giao diện dùng chung của ReminderT (5.1: Giao diện 2.0).
///
/// 5.1: chủ đề màu ở lib/ui/palette.dart (Xanh tím, Tre xanh, Lavender, Đào,
/// Biển, Đêm, Theo hình nền). Chế độ tối dùng nền xám than ấm (không đen
/// tuyệt đối). Bo góc thẻ 22, nút 16, bảng trượt 28; lưới 4/8.
///
/// * Màu chủ đạo: xanh tím [brandIndigo] (phát triển từ xanh dương cũ);
///   mint, đào, lavender là màu phụ dùng cho minh hoạ, thói quen, ghi chú.
/// * Nền sáng màu kem nhẹ; nền tối xanh than. Thẻ trắng / xanh than nhạt,
///   bóng rất nhẹ chỉ ở thẻ nổi (Tiếp theo, đồng hồ tập trung).
/// * Phông Be Vietnam Pro (hiển thị dấu tiếng Việt rõ).
/// * Màu nhấn có mục đích: đỏ = lỗi / quá hạn, xanh lá = đã xong,
///   tím = đã hoãn nhắc, cam = ưu tiên cao. Luôn kèm chữ hoặc biểu tượng.
/// * Khoảng cách theo bước 4; bo góc 14 (ô nhập, nút) và 20 (thẻ), 28 (bảng trượt).
/// * Biểu tượng: bộ Material bo tròn (…_rounded) cho toàn app.
/// * Vùng chạm tối thiểu 48 × 48.
const brandBlue = Color(0xFF2457C5);
const brandIndigo = Color(0xFF5B4BDB);
const accentMint = Color(0xFF3CC8A0);
const accentPeach = Color(0xFFFFB48A);
const accentLavender = Color(0xFFB9A7FF);
const appFont = 'BeVietnamPro';

/// Màu chủ đề người dùng chọn được.
const themeSeeds = <(String, int)>[
  ('Xanh tím', 0xFF5B4BDB),
  ('Xanh dương', 0xFF2457C5),
  ('Mint', 0xFF13987A),
  ('Đào', 0xFFD8643C),
  ('Lavender', 0xFF8A6FE8),
];

/// Khoảng cách.
abstract final class Gap {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const page = 16.0; // Lề trái/phải của trang.
  static const fabClearance = 132.0; // 5.1: chừa chỗ cho thanh tab nổi và nút + ở cuối danh sách.
}

/// Mật độ hiển thị: gọn hoặc rộng. Vùng chạm vẫn tối thiểu 48.
@immutable
class Density extends ThemeExtension<Density> {
  final double tilePad; // Lề trên/dưới trong thẻ việc.
  final double tileGap; // Khoảng cách giữa các thẻ.
  final bool compact;
  const Density({required this.tilePad, required this.tileGap, required this.compact});
  static const comfortable = Density(tilePad: 8, tileGap: 4, compact: false);
  static const dense = Density(tilePad: 2, tileGap: 2, compact: true);
  @override
  Density copyWith({double? tilePad, double? tileGap, bool? compact}) =>
      Density(tilePad: tilePad ?? this.tilePad, tileGap: tileGap ?? this.tileGap, compact: compact ?? this.compact);
  @override
  Density lerp(Density? other, double t) => t < 0.5 ? this : (other ?? this);
}

/// Bo góc.
abstract final class Radii {
  static const sm = 10.0;
  static const md = 14.0;
  static const button = 16.0; // Nút (14–16).
  static const lg = 22.0; // Thẻ (20–24).
  static const xl = 28.0; // Bảng trượt, thanh tab nổi.
}

/// Tuỳ chọn trải nghiệm (hiệu ứng) đưa vào theme để mọi widget đọc được.
@immutable
class Prefs extends ThemeExtension<Prefs> {
  final bool effects;
  final bool companion;

  /// 5.1: hiệu ứng kính mờ (tắt được; tắt thì dùng nền đặc, nhẹ cho máy yếu).
  final bool glass;
  const Prefs({this.effects = true, this.companion = true, this.glass = true});
  @override
  Prefs copyWith({bool? effects, bool? companion, bool? glass}) =>
      Prefs(effects: effects ?? this.effects, companion: companion ?? this.companion, glass: glass ?? this.glass);
  @override
  Prefs lerp(Prefs? other, double t) => t < 0.5 ? this : (other ?? this);
}

/// 5.1: màu thương hiệu theo chủ đề đang chọn (mint = xong, accent = đào /
/// san hô hoặc màu mùa, leaf = hoạ tiết lá tre ở đầu trang).
@immutable
class Brand extends ThemeExtension<Brand> {
  final Color mint;
  final Color mintSoft;
  final Color accent;
  final Color accentSoft;
  final Color leaf;
  final Color headerTop; // Màu đầu gradient nền trang.
  final Season season;
  const Brand({
    required this.mint,
    required this.mintSoft,
    required this.accent,
    required this.accentSoft,
    required this.leaf,
    required this.headerTop,
    this.season = Season.none,
  });

  @override
  Brand copyWith({Color? mint, Color? accent, Season? season}) => Brand(
        mint: mint ?? this.mint,
        mintSoft: mintSoft,
        accent: accent ?? this.accent,
        accentSoft: accentSoft,
        leaf: leaf,
        headerTop: headerTop,
        season: season ?? this.season,
      );

  @override
  Brand lerp(Brand? other, double t) {
    if (other == null) return this;
    return Brand(
      mint: Color.lerp(mint, other.mint, t)!,
      mintSoft: Color.lerp(mintSoft, other.mintSoft, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      leaf: Color.lerp(leaf, other.leaf, t)!,
      headerTop: Color.lerp(headerTop, other.headerTop, t)!,
      season: t < .5 ? season : other.season,
    );
  }
}

/// Bóng mềm cho thẻ nổi (dùng có chọn lọc).
List<BoxShadow> softShadow(BuildContext context) => Theme.of(context).brightness == Brightness.dark
    ? const []
    : [BoxShadow(color: const Color(0xFF5B4BDB).withValues(alpha: .08), blurRadius: 18, offset: const Offset(0, 6))];

/// Màu trạng thái theo chế độ sáng/tối, đủ tương phản trên nền của app.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  final Color done;
  final Color snoozed;
  final Color high;
  final Color subtle; // Chữ phụ.

  const StatusColors({required this.done, required this.snoozed, required this.high, required this.subtle});

  static const light = StatusColors(
    done: Color(0xFF1E6B3E), // 6.4:1 trên nền trắng.
    snoozed: Color(0xFF6A3FB5),
    high: Color(0xFFB54708),
    subtle: Color(0xFF5B6170),
  );
  static const dark = StatusColors(
    done: Color(0xFF7DD3A0),
    snoozed: Color(0xFFC6A8FF),
    high: Color(0xFFFFB27A),
    subtle: Color(0xFFB4B9C6),
  );

  @override
  StatusColors copyWith({Color? done, Color? snoozed, Color? high, Color? subtle}) => StatusColors(
        done: done ?? this.done,
        snoozed: snoozed ?? this.snoozed,
        high: high ?? this.high,
        subtle: subtle ?? this.subtle,
      );

  @override
  StatusColors lerp(StatusColors? other, double t) {
    if (other == null) return this;
    return StatusColors(
      done: Color.lerp(done, other.done, t)!,
      snoozed: Color.lerp(snoozed, other.snoozed, t)!,
      high: Color.lerp(high, other.high, t)!,
      subtle: Color.lerp(subtle, other.subtle, t)!,
    );
  }
}

/// Nhịp chuyển động thống nhất của 5.1 (150–350 ms). Luôn đi qua
/// [AppThemeX.motion] để tự về 0 khi giảm chuyển động / tắt hiệu ứng.
abstract final class Motion {
  static const fast = Duration(milliseconds: 150); // Nhấn, đổi trạng thái nhỏ.
  static const normal = Duration(milliseconds: 220); // Hiện/ẩn, đổi chỗ.
  static const slow = Duration(milliseconds: 350); // Bảng trượt, chuyển màn.
  static const enter = Curves.easeOutCubic;
  static const bounce = Curves.easeOutBack; // "Đàn hồi" nhẹ, không nảy quá đà.
}

extension AppThemeX on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  StatusColors get status => Theme.of(this).extension<StatusColors>() ?? StatusColors.light;
  Density get density => Theme.of(this).extension<Density>() ?? Density.comfortable;
  Brand get brand => Theme.of(this).extension<Brand>() ?? _fallbackBrand;

  /// Kính mờ được bật (tắt khi người dùng tắt hiệu ứng hoặc tắt riêng kính mờ).
  bool get glassOn => (Theme.of(this).extension<Prefs>()?.glass ?? true) && (Theme.of(this).extension<Prefs>()?.effects ?? true);

  /// Người dùng bật "giảm chuyển động" trong hệ thống.
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;

  /// Hiệu ứng trang trí được bật (người dùng không tắt và máy không giảm chuyển động).
  bool get effectsOn => !reduceMotion && (Theme.of(this).extension<Prefs>()?.effects ?? true);

  /// Thời lượng chuyển động, bằng 0 khi người dùng muốn giảm chuyển động
  /// hoặc tắt hiệu ứng.
  Duration motion([Duration d = const Duration(milliseconds: 200)]) => effectsOn ? d : Duration.zero;

  /// Kiểu chuyển động cho bảng trượt từ dưới lên: đàn hồi nhẹ khi mở,
  /// tắt hẳn khi giảm chuyển động.
  AnimationStyle get sheetMotion => effectsOn
      ? AnimationStyle(duration: Motion.slow, curve: Motion.bounce, reverseDuration: Motion.normal, reverseCurve: Curves.easeInCubic)
      : AnimationStyle.noAnimation;
}

const _fallbackBrand = Brand(
  mint: Color(0xFF13795B),
  mintSoft: Color(0xFFDDF6EE),
  accent: Color(0xFFD9613F),
  accentSoft: Color(0xFFFFE8E1),
  leaf: Color(0x125B4BDB),
  headerTop: Color(0xFFE9E5FF),
);

/// Bề mặt chế độ tối: xám than ấm, sáng dần theo bậc (không đen tuyệt đối).
const _darkSurfaces = [
  Color(0xFF16151B), // lowest
  Color(0xFF24232B), // low (thẻ)
  Color(0xFF29282F), // container
  Color(0xFF312F39), // high
  Color(0xFF3A3843), // highest
  Color(0xFF45434F), // outlineVariant
];

/// 5.4.1: sáu bậc bề mặt (thấp nhất, thẻ, khung, cao, cao nhất, viền nhạt) từ
/// màu thẻ người dùng chọn: bậc cao hơn đậm dần về phía màu chữ (sáng) hoặc
/// sáng dần (tối), giống cách các bậc mặc định được làm.
List<Color> cardSurfaces(Color card, {required bool dark}) {
  Color mix(Color c, double a) => Color.alphaBlend(c.withValues(alpha: a), card);
  if (dark) {
    return [
      mix(Colors.black, .28),
      card,
      mix(Colors.white, .03),
      mix(Colors.white, .07),
      mix(Colors.white, .11),
      mix(Colors.white, .17),
    ];
  }
  const ink = Color(0xFF24212E);
  return [card, card, mix(ink, .04), mix(ink, .07), mix(ink, .10), mix(ink, .12)];
}

ThemeData buildTheme(
  Brightness brightness, {
  int seed = 0xFF5B4BDB,
  AppPalette? palette,
  Season season = Season.none,
  bool compact = false,
  bool effects = true,
  bool companion = true,
  bool glass = true,
  // 5.4: có ảnh nền trên mọi màn: nền trang trong suốt để thấy ảnh phía sau.
  bool imageBackground = false,
  // 5.4.1: phông chữ người dùng chọn (null = phông của máy).
  String? fontFamily = appFont,
  bool tabularFigures = true,
}) {
  final dark = brightness == Brightness.dark;
  final pal = palette ?? paletteFromSeed(seed);
  final primary = pal.primaryFor(dark);
  final bg = pal.backgroundFor(dark);
  final seasonal = seasonAccent(season);
  final accent = seasonal == null ? pal.accentFor(dark) : (dark ? seasonal.$2 : seasonal.$1);
  final mint = pal.mintFor(dark);
  // 5.4.1: màu thẻ tự chọn; các bậc bề mặt khác suy ra từ nó.
  final card = pal.cardFor(dark);
  final cardSteps = card == null ? const <Color>[] : cardSurfaces(card, dark: dark);
  final base0 = ColorScheme.fromSeed(
    seedColor: pal.primary,
    brightness: brightness,
    primary: primary,
    error: dark ? const Color(0xFFFF8A80) : const Color(0xFFB3261E),
  );
  final scheme = base0.copyWith(
    onPrimary: dark ? const Color(0xFF1B1838) : Colors.white,
    tertiary: accent,
    tertiaryContainer: Color.alphaBlend(accent.withValues(alpha: dark ? .22 : .16), bg),
    onTertiaryContainer: dark ? accent : Color.lerp(accent, Colors.black, .45),
    // Nền: kem pha chút màu chủ đạo (sáng) / xám than ấm (tối); thẻ sáng hơn nền một bậc.
    surface: bg,
    surfaceContainerLowest: card != null ? cardSteps[0] : (dark ? _darkSurfaces[0] : Colors.white),
    surfaceContainerLow: card != null ? cardSteps[1] : (dark ? _darkSurfaces[1] : Colors.white),
    surfaceContainer: card != null
        ? cardSteps[2]
        : (dark ? _darkSurfaces[2] : Color.alphaBlend(primary.withValues(alpha: .04), const Color(0xFFF3F1F6))),
    surfaceContainerHigh: card != null
        ? cardSteps[3]
        : (dark ? _darkSurfaces[3] : Color.alphaBlend(primary.withValues(alpha: .06), const Color(0xFFEDEAF2))),
    surfaceContainerHighest: card != null
        ? cardSteps[4]
        : (dark ? _darkSurfaces[4] : Color.alphaBlend(primary.withValues(alpha: .08), const Color(0xFFE6E2EC))),
    outlineVariant: card != null
        ? cardSteps[5]
        : (dark ? _darkSurfaces[5] : Color.alphaBlend(primary.withValues(alpha: .06), const Color(0xFFE3DFE8))),
    onSurface: dark ? const Color(0xFFEDEBF4) : const Color(0xFF24212E),
    onSurfaceVariant: dark ? const Color(0xFFB9B5C6) : const Color(0xFF5E5A6B),
  );
  final brand = Brand(
    mint: mint,
    mintSoft: Color.alphaBlend(mint.withValues(alpha: dark ? .2 : .14), bg),
    accent: accent,
    accentSoft: Color.alphaBlend(accent.withValues(alpha: dark ? .2 : .14), bg),
    leaf: (dark ? primary : primary).withValues(alpha: dark ? .07 : .08),
    headerTop: Color.alphaBlend(primary.withValues(alpha: dark ? .18 : .12), bg),
    season: season,
  );
  final base = ThemeData(colorScheme: scheme, brightness: brightness, fontFamily: fontFamily);
  final geo = Typography.englishLike2021;
  // Gắn kích cỡ chữ chuẩn để các kiểu chữ dùng trong theme (thanh tiêu đề,
  // nút, chip) có cỡ đúng thay vì mặc định 14.
  // Thang chữ Be Vietnam Pro rõ thứ bậc: tiêu đề đậm, chữ thân thường;
  // mọi chữ số dùng chữ số đều (tabular) để giờ, đếm ngược không "nhảy".
  const tab = [FontFeature.tabularFigures()];
  TextStyle? tf(TextStyle? t) => tabularFigures ? t?.copyWith(fontFeatures: tab) : t;
  final t0 = Typography.englishLike2021.merge(base.textTheme).copyWith(
    displaySmall: geo.displaySmall!.merge(base.textTheme.displaySmall).copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.5),
    headlineMedium: geo.headlineMedium!.merge(base.textTheme.headlineMedium).copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
    headlineSmall: geo.headlineSmall!.merge(base.textTheme.headlineSmall).copyWith(fontWeight: FontWeight.w700),
    titleLarge: geo.titleLarge!.merge(base.textTheme.titleLarge).copyWith(fontWeight: FontWeight.w700),
    titleMedium: geo.titleMedium!.merge(base.textTheme.titleMedium).copyWith(fontWeight: FontWeight.w600),
    titleSmall: geo.titleSmall!.merge(base.textTheme.titleSmall).copyWith(fontWeight: FontWeight.w600),
    labelLarge: geo.labelLarge!.merge(base.textTheme.labelLarge).copyWith(fontWeight: FontWeight.w600),
  );
  final text = TextTheme(
    displayLarge: tf(t0.displayLarge),
    displayMedium: tf(t0.displayMedium),
    displaySmall: tf(t0.displaySmall),
    headlineLarge: tf(t0.headlineLarge),
    headlineMedium: tf(t0.headlineMedium),
    headlineSmall: tf(t0.headlineSmall),
    titleLarge: tf(t0.titleLarge),
    titleMedium: tf(t0.titleMedium),
    titleSmall: tf(t0.titleSmall),
    bodyLarge: tf(t0.bodyLarge),
    bodyMedium: tf(t0.bodyMedium),
    bodySmall: tf(t0.bodySmall),
    labelLarge: tf(t0.labelLarge),
    labelMedium: tf(t0.labelMedium),
    labelSmall: tf(t0.labelSmall),
  );
  const shape12 = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Radii.md)));
  const pill = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Radii.button)));
  const minButton = Size(48, 48);
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: imageBackground ? Colors.transparent : scheme.surface,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    extensions: [
      (dark ? StatusColors.dark : StatusColors.light).copyWith(done: mint, high: dark ? accent : Color.lerp(accent, Colors.black, .12)),
      compact ? Density.dense : Density.comfortable,
      Prefs(effects: effects, companion: companion, glass: glass),
      brand,
    ],
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(24))),
      titleTextStyle: geo.titleLarge!.merge(base.textTheme.titleLarge).copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: imageBackground ? scheme.surface.withValues(alpha: .82) : scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 1,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(Radii.lg)),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: dark ? .45 : .5)),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.6 : 0.7),
      border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(Radii.md)), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(Radii.md)),
          borderSide: BorderSide(color: scheme.primary, width: 2)),
      errorBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radius.circular(Radii.md)),
          borderSide: BorderSide(color: scheme.error, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: minButton, shape: pill, textStyle: text.labelLarge),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: minButton, shape: pill, textStyle: text.labelLarge),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minButton, shape: shape12, textStyle: text.labelLarge),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: minButton)),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      // Ít viền: chip dùng nền nhạt thay cho đường viền.
      side: BorderSide.none,
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.primaryContainer,
      labelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: Gap.lg),
      minVerticalPadding: 10,
      shape: shape12,
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant.withValues(alpha: 0.6), space: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: shape12,
      showCloseIcon: true,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      shape: const StadiumBorder(),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(text.labelMedium),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      showDragHandle: true,
      backgroundColor: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.primaryContainer.withValues(alpha: 0.6),
    ),
  );
}
