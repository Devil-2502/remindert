import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// 5.4: chủ đề người dùng tự tạo ("Chủ đề của tôi").
///
/// Lưu trong cài đặt `custom_themes` (JSON), mã chủ đề bắt đầu bằng `c_`.
/// Mỗi chủ đề có màu chính, màu nhấn, màu nền, màu hoàn thành và màu thẻ
/// (5.4.1) cho cả chế độ sáng và tối; bản tối tự tạo từ bản sáng nếu người
/// dùng không tự chọn. Màu thẻ null = tự tính từ nền như các chủ đề có sẵn.
@immutable
class CustomTheme {
  final String id;
  final String name;
  final Color primary;
  final Color primaryDark;
  final Color accent;
  final Color accentDark;
  final Color background;
  final Color backgroundDark;
  final Color mint;
  final Color mintDark;
  final Color? card;
  final Color? cardDark;

  const CustomTheme({
    required this.id,
    required this.name,
    required this.primary,
    required this.primaryDark,
    required this.accent,
    required this.accentDark,
    required this.background,
    required this.backgroundDark,
    this.mint = defaultMint,
    this.mintDark = defaultMintDark,
    this.card,
    this.cardDark,
  });

  static const prefix = 'c_';
  static bool isCustomId(String? id) => id != null && id.startsWith(prefix);

  static const defaultMint = Color(0xFF13795B);
  static const defaultMintDark = Color(0xFF7FE0C2);

  /// Tạo chủ đề từ các màu của chế độ sáng; bản tối tự suy ra.
  factory CustomTheme.derive({
    required String id,
    required String name,
    required Color primary,
    required Color accent,
    required Color background,
    Color mint = defaultMint,
    Color? card,
  }) =>
      CustomTheme(
        id: id,
        name: name,
        primary: primary,
        primaryDark: primary,
        accent: accent,
        accentDark: accent,
        background: background,
        backgroundDark: background,
        mint: mint,
        mintDark: mint,
        card: card,
      ).withDerivedDark();

  /// Bắt đầu từ một chủ đề có sẵn.
  factory CustomTheme.fromPalette(AppPalette p, {required String id, String? name}) => CustomTheme(
        id: id,
        name: name ?? '${p.name} của tôi',
        primary: p.primary,
        primaryDark: p.primaryDark,
        accent: p.accent,
        accentDark: p.accentDark,
        background: p.background,
        backgroundDark: p.backgroundDark,
        mint: p.mint,
        mintDark: p.mintDark,
        card: p.card,
        cardDark: p.cardDark,
      );

  /// [clearCard] / [clearCardDark] bỏ màu thẻ tự chọn (về tự động).
  CustomTheme copyWith({
    String? id,
    String? name,
    Color? primary,
    Color? primaryDark,
    Color? accent,
    Color? accentDark,
    Color? background,
    Color? backgroundDark,
    Color? mint,
    Color? mintDark,
    Color? card,
    Color? cardDark,
    bool clearCard = false,
    bool clearCardDark = false,
  }) =>
      CustomTheme(
        id: id ?? this.id,
        name: name ?? this.name,
        primary: primary ?? this.primary,
        primaryDark: primaryDark ?? this.primaryDark,
        accent: accent ?? this.accent,
        accentDark: accentDark ?? this.accentDark,
        background: background ?? this.background,
        backgroundDark: backgroundDark ?? this.backgroundDark,
        mint: mint ?? this.mint,
        mintDark: mintDark ?? this.mintDark,
        card: clearCard ? null : (card ?? this.card),
        cardDark: clearCardDark ? null : (cardDark ?? this.cardDark),
      );

  /// Tạo lại bản tối từ bản sáng.
  CustomTheme withDerivedDark() => CustomTheme(
        id: id,
        name: name,
        primary: primary,
        primaryDark: darkVariant(primary),
        accent: accent,
        accentDark: darkVariant(accent, lightness: .80),
        background: background,
        backgroundDark: darkBackground(primary),
        mint: mint,
        mintDark: darkVariant(mint, lightness: .72),
        card: card,
        cardDark: card == null ? null : darkCard(card!),
      );

  AppPalette toPalette() => AppPalette(
        id: id,
        name: name,
        primary: primary,
        primaryDark: primaryDark,
        accent: accent,
        accentDark: accentDark,
        mint: mint,
        mintDark: mintDark,
        background: background,
        backgroundDark: backgroundDark,
        card: card,
        cardDark: cardDark,
      );

  List<Color> get _colors => [primary, primaryDark, accent, accentDark, background, backgroundDark, mint, mintDark];

  Map<String, Object?> toJson() => {
        'id': id,
        'n': name,
        'c': [for (final c in _colors) c.toARGB32()],
        if (card != null || cardDark != null) 'k': [card?.toARGB32(), cardDark?.toARGB32()],
      };

  /// Đọc JSON; nhận cả dạng 6 màu của 5.4 (màu hoàn thành mặc định, thẻ tự động).
  static CustomTheme? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], name = j['n'], c = j['c'];
    if (id is! String || !isCustomId(id) || name is! String || c is! List || (c.length != 6 && c.length != 8)) {
      return null;
    }
    if (c.any((e) => e is! int)) return null;
    final cs = [for (final e in c) Color((e as int) | 0xFF000000)];
    Color? cardAt(int i) {
      final k = j['k'];
      if (k is! List || k.length <= i || k[i] is! int) return null;
      return Color((k[i] as int) | 0xFF000000);
    }

    return CustomTheme(
      id: id,
      name: name.trim().isEmpty ? 'Chủ đề' : name.trim(),
      primary: cs[0],
      primaryDark: cs[1],
      accent: cs[2],
      accentDark: cs[3],
      background: cs[4],
      backgroundDark: cs[5],
      mint: cs.length == 8 ? cs[6] : defaultMint,
      mintDark: cs.length == 8 ? cs[7] : defaultMintDark,
      card: cardAt(0),
      cardDark: cardAt(1),
    );
  }

  static List<CustomTheme> parseList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return [for (final e in list) ?fromJson(e)];
    } catch (_) {
      return [];
    }
  }

  static String encodeList(List<CustomTheme> themes) => jsonEncode([for (final t in themes) t.toJson()]);

  static String _hex6(Color c) => c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2);

  /// Mã chia sẻ ngắn, ví dụ `RT2-eyJu...`. Người nhận dán vào "Nhập mã chủ đề".
  /// 5.4.1 dùng RT2 (thêm màu hoàn thành, màu thẻ); vẫn đọc được mã RT1 cũ.
  String get shareCode {
    final body = jsonEncode({
      'n': name,
      'c': [for (final c in _colors) _hex6(c)],
      if (card != null || cardDark != null) 'k': [card == null ? '' : _hex6(card!), cardDark == null ? '' : _hex6(cardDark!)],
    });
    return 'RT2-${base64Url.encode(utf8.encode(body)).replaceAll('=', '')}';
  }

  /// Có chứa mã chủ đề (RT1 hoặc RT2) không, để tự dán từ bộ nhớ tạm.
  static bool looksLikeCode(String? s) => s != null && RegExp(r'RT[12]-').hasMatch(s);

  /// Đọc mã chia sẻ; null nếu mã sai. [id] là mã mới cho chủ đề nhập vào.
  static CustomTheme? fromShareCode(String code, {required String id}) {
    var s = code.trim();
    final m = RegExp(r'RT([12])-').firstMatch(s);
    if (m == null) return null;
    final want = m.group(1) == '1' ? 6 : 8;
    s = s.substring(m.end).split(RegExp(r'\s')).first;
    try {
      final padded = s.padRight((s.length + 3) ~/ 4 * 4, '=');
      final j = jsonDecode(utf8.decode(base64Url.decode(padded)));
      if (j is! Map || j['c'] is! List || (j['c'] as List).length != want) return null;
      int? parse(Object? e) {
        final v = int.tryParse('$e', radix: 16);
        return v == null || v < 0 || v > 0xFFFFFF ? null : 0xFF000000 | v;
      }

      final cs = <int>[];
      for (final e in j['c'] as List) {
        final v = parse(e);
        if (v == null) return null;
        cs.add(v);
      }
      final k = j['k'];
      final cards = <int?>[
        for (var i = 0; i < 2; i++) k is List && k.length > i && '${k[i]}'.isNotEmpty ? parse(k[i]) : null,
      ];
      final n = j['n'];
      return fromJson({
        'id': id,
        'n': n is String ? n : 'Chủ đề',
        'c': cs,
        if (cards.any((e) => e != null)) 'k': cards,
      });
    } catch (_) {
      return null;
    }
  }

  /// Cảnh báo dễ đọc (rỗng = ổn). Ngưỡng WCAG: chữ 4.5, thành phần giao diện 3.
  List<String> get warnings => contrastWarnings(this);

  @override
  bool operator ==(Object other) =>
      other is CustomTheme &&
      other.id == id &&
      other.name == name &&
      _listEq(other._colors, _colors) &&
      other.card == card &&
      other.cardDark == cardDark;

  @override
  int get hashCode => Object.hash(id, name, Object.hashAll(_colors), card, cardDark);
}

bool _listEq(List<Color> a, List<Color> b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Màu cho chế độ tối: cùng sắc, sáng hơn để đủ tương phản trên nền tối.
Color darkVariant(Color c, {double lightness = .78}) {
  final h = HSLColor.fromColor(c);
  return Color(h.withLightness(lightness).withSaturation(h.saturation.clamp(0, .85)).toColor().toARGB32());
}

/// Nền tối: xám than pha chút màu chính.
Color darkBackground(Color primary) =>
    Color(Color.alphaBlend(primary.withValues(alpha: .06), const Color(0xFF1C1B22)).toARGB32());

/// Thẻ ở chế độ tối: cùng độ tối với thẻ mặc định (#24232B), giữ chút sắc của
/// thẻ sáng; thẻ trắng / xám thì dùng luôn thẻ tối mặc định.
Color darkCard(Color card) {
  final h = HSLColor.fromColor(card);
  if (h.saturation < .05) return const Color(0xFF24232B);
  return Color(HSLColor.fromAHSL(1, h.hue, h.saturation.clamp(0, .22), .155).toColor().toARGB32());
}

/// Màu chữ chính của app trên nền sáng / tối (xem buildTheme).
const _inkLight = Color(0xFF24212E);
const _inkDark = Color(0xFFEDEBF4);

List<String> contrastWarnings(CustomTheme t) {
  final out = <String>[];
  if (contrastRatio(_inkLight, t.background) < 4.5) out.add('Nền sáng hơi tối: chữ khó đọc. Chọn nền nhạt hơn.');
  if (contrastRatio(_inkDark, t.backgroundDark) < 4.5) out.add('Nền tối hơi sáng: chữ khó đọc. Chọn nền tối hơn.');
  if (contrastRatio(Colors.white, t.primary) < 4.5) out.add('Chữ trắng trên nút màu chính khó đọc. Chọn màu chính đậm hơn.');
  if (contrastRatio(t.primary, t.background) < 3) out.add('Màu chính khó thấy trên nền sáng.');
  if (contrastRatio(t.primaryDark, t.backgroundDark) < 3) out.add('Màu chính (tối) khó thấy trên nền tối.');
  if (contrastRatio(const Color(0xFF1B1838), t.primaryDark) < 4.5) {
    out.add('Chữ trên nút ở chế độ tối khó đọc. Chọn màu chính (tối) sáng hơn.');
  }
  // 5.4.1: màu hoàn thành và màu thẻ.
  if (contrastRatio(t.mint, t.background) < 3) out.add('Màu hoàn thành khó thấy trên nền sáng. Chọn màu đậm hơn.');
  if (contrastRatio(t.mintDark, t.backgroundDark) < 3) out.add('Màu hoàn thành (tối) khó thấy trên nền tối. Chọn màu sáng hơn.');
  final card = t.card, cardDark = t.cardDark;
  if (card != null) {
    if (contrastRatio(_inkLight, card) < 4.5) out.add('Màu thẻ hơi tối: chữ trên thẻ khó đọc. Chọn thẻ nhạt hơn.');
    if (contrastRatio(t.primary, card) < 3) out.add('Màu chính khó thấy trên thẻ.');
  }
  if (cardDark != null) {
    if (contrastRatio(_inkDark, cardDark) < 4.5) out.add('Màu thẻ (tối) hơi sáng: chữ trên thẻ khó đọc. Chọn thẻ tối hơn.');
    if (contrastRatio(t.primaryDark, cardDark) < 3) out.add('Màu chính (tối) khó thấy trên thẻ tối.');
  }
  return out;
}

/// Màu gợi ý trong bảng chọn màu.
const presetColors = <int>[
  0xFF5B4BDB, 0xFF7A5BD6, 0xFF4B4FC8, 0xFF1C6EA4, 0xFF0B7A8F, 0xFF2E7D5B, //
  0xFF13795B, 0xFF5D7A1F, 0xFF9A7B1C, 0xFFB7700B, 0xFFB04A28, 0xFFD9613F, //
  0xFFC2417A, 0xFFA3367F, 0xFF6D4C41, 0xFF455A64, 0xFF37474F, 0xFF212121, //
];

/// Nền sáng gợi ý.
const presetBackgrounds = <int>[
  0xFFF8F6FB, 0xFFFFFFFF, 0xFFF5F8F3, 0xFFF4F8FB, 0xFFFCF7F4, 0xFFFFF8E7, //
  0xFFFDF2F6, 0xFFF1F4F9, 0xFFF3F1EC, 0xFFEFF6F5, //
];

/// Nền tối gợi ý.
const presetDarkBackgrounds = <int>[
  0xFF1C1B22, 0xFF121212, 0xFF17171E, 0xFF1A2026, 0xFF1B2220, 0xFF231D1A, 0xFF201A24, 0xFF000000, //
];

/// 5.4.1: màu thẻ sáng gợi ý (trắng, kem, giấy, sương…).
const presetCards = <int>[
  0xFFFFFFFF, 0xFFFFFDF7, 0xFFFFFBF0, 0xFFFBF6EA, 0xFFF9FBF7, 0xFFF7FBFF, //
  0xFFFFF7FA, 0xFFFAF7FF, 0xFFF5F5F5, 0xFFFFF9E6, //
];

/// 5.4.1: màu thẻ tối gợi ý.
const presetDarkCards = <int>[
  0xFF24232B, 0xFF1E1E1E, 0xFF22262E, 0xFF1F2A2E, 0xFF232A24, 0xFF2B2420, 0xFF2A2230, 0xFF111111, //
];

/// 5.4.1: màu hoàn thành gợi ý (xanh lá là quen nhất, nhưng tuỳ ý).
const presetMints = <int>[
  0xFF13795B, 0xFF2E7D32, 0xFF00796B, 0xFF1C6EA4, 0xFF5B4BDB, 0xFF8E24AA, //
  0xFFC2417A, 0xFFB7700B, 0xFF5D7A1F, 0xFF455A64, //
];

CustomTheme _tpl(String key, String name, int primary, int accent, int background, {int? mint, int? card}) =>
    CustomTheme.derive(
      id: '${CustomTheme.prefix}mau_$key',
      name: name,
      primary: Color(primary),
      accent: Color(accent),
      background: Color(background),
      mint: Color(mint ?? CustomTheme.defaultMint.toARGB32()),
      card: card == null ? null : Color(card),
    );

/// 5.4.1: mẫu chủ đề có sẵn ("Mẫu có sẵn" trong Cài đặt > Giao diện). Chọn một
/// mẫu sẽ mở màn tạo chủ đề với các màu này để chỉnh tiếp rồi lưu thành của mình.
/// Mọi mẫu đều qua kiểm tra tương phản (test/v541_colors_test.dart).
final themeTemplates = <CustomTheme>[
  _tpl('anhdao', 'Hoa anh đào', 0xFFB8336A, 0xFF7A5BD6, 0xFFFDF3F7, mint: 0xFF2E7D5B, card: 0xFFFFFAFC),
  _tpl('matcha', 'Trà xanh', 0xFF4F6B1E, 0xFFB7700B, 0xFFF5F7EE, mint: 0xFF2E7D32, card: 0xFFFDFEF9),
  _tpl('caphe', 'Cà phê sữa', 0xFF6D4C41, 0xFFB7700B, 0xFFF7F1EA, mint: 0xFF5D7A1F, card: 0xFFFFFBF5),
  _tpl('bien', 'Biển sâu', 0xFF0D5C8C, 0xFFD9613F, 0xFFF2F7FB, mint: 0xFF00796B),
  _tpl('hoanghon', 'Hoàng hôn', 0xFFB04A28, 0xFF6A5AE0, 0xFFFFF6F0, mint: 0xFF13795B, card: 0xFFFFFCF9),
  _tpl('oaihuong', 'Oải hương', 0xFF6B4FBF, 0xFFC2417A, 0xFFF8F5FD, mint: 0xFF13795B),
  _tpl('bacha', 'Bạc hà', 0xFF00796B, 0xFFC2417A, 0xFFF0F8F6, mint: 0xFF2E7D32, card: 0xFFFBFEFD),
  _tpl('rung', 'Rừng thông', 0xFF2E5E3E, 0xFFB7700B, 0xFFF3F6F2, mint: 0xFF1C6EA4),
  _tpl('keo', 'Kẹo ngọt', 0xFFA3367F, 0xFF1C6EA4, 0xFFFFF5FA, mint: 0xFF00796B, card: 0xFFFFFCFE),
  _tpl('giay', 'Giấy cũ', 0xFF7B5B3A, 0xFFA3367F, 0xFFF3EAD8, mint: 0xFF4F6B1E, card: 0xFFFBF6EA),
  _tpl('chi', 'Than chì', 0xFF37474F, 0xFFD9613F, 0xFFF4F4F4, mint: 0xFF2E7D5B, card: 0xFFFFFFFF),
  _tpl('dongnoi', 'Đồng nội', 0xFF8A5A00, 0xFF2E7D5B, 0xFFFFFAEB, mint: 0xFF2E7D32, card: 0xFFFFFDF5),
];
