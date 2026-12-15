import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/screens/theme_studio.dart';
import 'package:app_remind/ui/color_library.dart';
import 'package:app_remind/ui/color_picker.dart';
import 'package:app_remind/ui/custom_theme.dart';
import 'package:app_remind/ui/fonts.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

/// 5.4.1: thêm màu tự chọn (kho màu, màu vừa dùng, mẫu có sẵn, màu thẻ,
/// màu hoàn thành) và phông chữ.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final base = CustomTheme.derive(
    id: 'c_t',
    name: 'Thử',
    primary: const Color(0xFF2E6B4F),
    accent: const Color(0xFFB7700B),
    background: const Color(0xFFF4F7F2),
  );

  group('Chủ đề: màu hoàn thành và màu thẻ', () {
    test('JSON 8 màu + thẻ: lưu rồi đọc lại đúng', () {
      final t = base.copyWith(mint: const Color(0xFF1C6EA4), card: const Color(0xFFFFFBF0)).withDerivedDark();
      expect(t.cardDark, isNotNull);
      expect(CustomTheme.parseList(CustomTheme.encodeList([t])), [t]);
      final p = t.toPalette();
      expect(p.mint, const Color(0xFF1C6EA4));
      expect(p.cardFor(false), const Color(0xFFFFFBF0));
      expect(p.cardFor(true), t.cardDark);
    });

    test('chủ đề lưu từ 5.4 (6 màu) vẫn đọc được: màu hoàn thành mặc định, thẻ tự động', () {
      final old = jsonEncode([
        {
          'id': 'c_cu',
          'n': 'Cũ',
          'c': [0xFF2E6B4F, 0xFF8ED9B4, 0xFFB7700B, 0xFFFFC870, 0xFFF4F7F2, 0xFF1C1B22],
        }
      ]);
      final t = CustomTheme.parseList(old).single;
      expect(t.mint, CustomTheme.defaultMint);
      expect(t.mintDark, CustomTheme.defaultMintDark);
      expect(t.card, isNull);
      expect(t.cardDark, isNull);
    });

    test('mã RT2 mang theo màu thẻ; mã RT1 cũ vẫn nhập được', () {
      final t = base.copyWith(card: const Color(0xFFFFFDF7), mint: const Color(0xFF00796B));
      final code = t.shareCode;
      expect(code, startsWith('RT2-'));
      final back = CustomTheme.fromShareCode('Dán: $code', id: 'c_moi')!;
      expect(back.card, const Color(0xFFFFFDF7));
      expect(back.cardDark, isNull);
      expect(back.mint, const Color(0xFF00796B));

      String hex(Color c) => c.toARGB32().toRadixString(16).substring(2);
      final rt1Body = jsonEncode({
        'n': 'Bạn gửi',
        'c': [for (final c in [base.primary, base.primaryDark, base.accent, base.accentDark, base.background, base.backgroundDark]) hex(c)],
      });
      final rt1 = 'RT1-${base64Url.encode(utf8.encode(rt1Body)).replaceAll('=', '')}';
      final fromOld = CustomTheme.fromShareCode(rt1, id: 'c_cu')!;
      expect(fromOld.name, 'Bạn gửi');
      expect(fromOld.primary, base.primary);
      expect(fromOld.mint, CustomTheme.defaultMint);
      expect(CustomTheme.looksLikeCode('xem nè RT1-abc'), isTrue);
      expect(CustomTheme.looksLikeCode('RT3-abc'), isFalse);
      // RT2 mà chỉ có 6 màu là mã hỏng.
      final bad = 'RT2-${base64Url.encode(utf8.encode(rt1Body)).replaceAll('=', '')}';
      expect(CustomTheme.fromShareCode(bad, id: 'c_x'), isNull);
    });

    test('cảnh báo khi thẻ tối quá hoặc màu hoàn thành khó thấy', () {
      expect(base.copyWith(card: const Color(0xFF555555)).warnings, contains(contains('Màu thẻ hơi tối')));
      expect(base.copyWith(mint: const Color(0xFFE0F2E9)).warnings, contains(contains('Màu hoàn thành khó thấy')));
      expect(base.copyWith(cardDark: const Color(0xFFDDDDDD)).warnings, contains(contains('Màu thẻ (tối)')));
    });

    test('bỏ màu thẻ về tự động', () {
      final t = base.copyWith(card: Colors.white, cardDark: Colors.black);
      expect(t.copyWith(clearCard: true).card, isNull);
      expect(t.copyWith(clearCard: true).cardDark, Colors.black);
      expect(t.copyWith(clearCardDark: true).cardDark, isNull);
    });

    test('màu thẻ đổi các bậc bề mặt; không chọn thì như cũ', () {
      final card = const Color(0xFFFFFBF0);
      final p = base.copyWith(card: card).withDerivedDark().toPalette();
      final light = buildTheme(Brightness.light, palette: p).colorScheme;
      expect(light.surfaceContainerLow, card);
      expect(light.surfaceContainerHighest.computeLuminance(), lessThan(card.computeLuminance()));
      final dark = buildTheme(Brightness.dark, palette: p).colorScheme;
      expect(dark.surfaceContainerLow, p.cardDark);
      final plain = buildTheme(Brightness.light, palette: base.toPalette()).colorScheme;
      expect(plain.surfaceContainerLow, Colors.white);
    });

    test('sửa màu nhấn của chủ đề đang dùng thì app vẽ lại (so đủ mọi màu)', () {
      final a = base.toPalette();
      final b = base.copyWith(accent: const Color(0xFF1C6EA4)).toPalette();
      expect(a == b, isFalse);
      expect(a == base.toPalette(), isTrue);
    });
  });

  group('Mẫu có sẵn và kho màu', () {
    test('12 mẫu, tên khác nhau, đều đủ tương phản cả sáng lẫn tối', () {
      expect(themeTemplates.length, 12);
      expect(themeTemplates.map((t) => t.name).toSet().length, 12);
      for (final t in themeTemplates) {
        expect(t.warnings, isEmpty, reason: t.name);
        expect(CustomTheme.isCustomId(t.id), isTrue);
      }
    });

    test('kho màu: khoảng 140 màu, 6 nhóm, không trùng trong nhóm', () {
      expect(colorFamilies.length, 6);
      expect(colorLibrarySize, greaterThanOrEqualTo(140));
      for (final f in colorFamilies) {
        expect(f.colors.toSet().length, f.colors.length, reason: f.name);
      }
    });

    test('dải đậm nhạt: 9 bậc, cùng sắc, nhạt dần đến đậm', () {
      final s = shadesOf(const Color(0xFF1C6EA4));
      expect(s.length, 9);
      for (var i = 1; i < s.length; i++) {
        expect(s[i].computeLuminance(), lessThan(s[i - 1].computeLuminance()));
      }
      expect(HSLColor.fromColor(s[4]).hue, closeTo(HSLColor.fromColor(const Color(0xFF1C6EA4)).hue, 2));
    });
  });

  group('Phông chữ', () {
    test('mỗi phông có tệp trong assets, khai báo trong pubspec và có giấy phép', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(appFonts.first.id, defaultFontId);
      expect(appFonts.length, greaterThanOrEqualTo(10));
      for (final f in appFonts) {
        if (f.family == null) continue;
        expect(pubspec, contains('family: ${f.family}'), reason: f.name);
        final files = Directory('assets/fonts')
            .listSync()
            .whereType<File>()
            .where((e) => e.path.replaceAll('\\', '/').contains('/${f.family}-'));
        expect(files, isNotEmpty, reason: f.name);
        if (f.license != null) expect(File('assets/fonts/licenses/${f.license}.txt').existsSync(), isTrue, reason: f.name);
      }
      expect(fontById('khong-co').id, defaultFontId);
    });

    test('buildTheme dùng phông được chọn; "Phông của máy" = không đặt phông', () {
      expect(buildTheme(Brightness.light, fontFamily: 'Nunito').textTheme.bodyLarge!.fontFamily, 'Nunito');
      expect(buildTheme(Brightness.light).textTheme.bodyLarge!.fontFamily, 'BeVietnamPro');
      expect(buildTheme(Brightness.light, fontFamily: null).textTheme.bodyLarge!.fontFamily, isNot('BeVietnamPro'));
    });
  });

  group('Lưu trong app', () {
    late Directory dir;
    setUp(() async {
      await AppDatabase.instance.close();
      dir = await Directory.systemTemp.createTemp('v541_colors');
      AppDatabase.pathOverride = '${dir.path}/test.db';
    });
    tearDown(() async {
      await AppDatabase.instance.close();
      await dir.delete(recursive: true);
    });

    test('phông chữ và màu vừa dùng được nhớ sau khi mở lại app', () async {
      final s = AppState();
      await s.setFont('mali');
      expect(s.font.family, 'Mali');
      for (var i = 0; i < 14; i++) {
        await s.rememberColor(Color(0xFF000000 | (i * 0x111111 % 0xFFFFFF)));
      }
      await s.rememberColor(const Color(0xFF5B4BDB));
      await s.rememberColor(const Color(0x805B4BDB)); // cùng màu, khác độ trong: không trùng
      expect(s.recentColors.length, AppState.recentColorsMax);
      expect(s.recentColors.first, const Color(0xFF5B4BDB));
      expect(s.recentColors.where((c) => c == const Color(0xFF5B4BDB)).length, 1);

      final again = AppState();
      await again.load();
      expect(again.fontId, 'mali');
      expect(again.recentColors, s.recentColors);
    });

    test('phông lạ trong cài đặt thì về mặc định', () async {
      final s = AppState();
      await s.setFont('khong-co');
      expect(s.fontId, defaultFontId);
    });
  });

  group('Giao diện', () {
    testWidgets('bảng chọn màu: kho màu theo nhóm, chọn màu pastel, màu vừa dùng hiện trước', (tester) async {
      Color? got;
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => got = await showColorPicker(c,
                  initial: const Color(0xFF5B4BDB), recent: const [Color(0xFFC2417A)]),
              child: const Text('Mở'),
            ),
          ),
        ),
        size: const Size(360, 800),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      expect(find.text('Màu vừa dùng'), findsOneWidget);
      expect(find.bySemanticsLabel('Màu #C2417A'), findsNWidgets(2), reason: 'màu vừa dùng + gợi ý');
      await tester.tap(find.text('Kho màu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pastel'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Màu #B3E5FC'));
      await tester.pumpAndSettle();
      // Một bậc đậm hơn trong dải đậm nhạt.
      final shades = shadesOf(const Color(0xFFB3E5FC));
      await tester.tap(find.bySemanticsLabel('Sắc độ ${hexOf(shades[5])}'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn'));
      await tester.pumpAndSettle();
      expect(got, shades[5]);
      expect(tester.takeException(), isNull);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('bảng chọn màu không tràn ở 320dp, chữ ${(scale * 100).toInt()}%', (tester) async {
        await pumpApp(
          tester,
          Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showColorPicker(c, initial: const Color(0xFF5B4BDB), recent: const [Color(0xFFC2417A)]),
                child: const Text('Mở'),
              ),
            ),
          ),
          size: const Size(320, 640),
          textScale: scale,
        );
        await tester.tap(find.text('Mở'));
        await tester.pumpAndSettle();
        for (final tab in ['Kho màu', 'Tự pha', 'Gợi ý']) {
          await tester.tap(find.text(tab));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: tab);
        }
      });
    }

    testWidgets('mẫu có sẵn: chọn "Cà phê sữa" rồi lưu thành chủ đề của mình', (tester) async {
      final s = sampleState();
      await pumpApp(
        tester,
        Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showThemeTemplates(c), child: const Text('Mở')))),
        state: s,
        size: const Size(390, 1800),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Mẫu Hoa anh đào'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Mẫu Cà phê sữa'));
      await tester.pumpAndSettle();
      expect(find.text('Tạo chủ đề'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Lưu và dùng'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Lưu và dùng'));
      await tester.pumpAndSettle();
      final saved = s.customThemes.single;
      expect(saved.name, 'Cà phê sữa');
      expect(saved.primary, const Color(0xFF6D4C41));
      expect(saved.card, const Color(0xFFFFFBF5));
      expect(saved.id, isNot(startsWith('c_mau_')), reason: 'mỗi lần dùng mẫu là một chủ đề mới');
      expect(s.paletteId, saved.id);
    });

    testWidgets('màn tạo chủ đề: đổi màu thẻ, màu hoàn thành, phối ngẫu nhiên vẫn dễ đọc', (tester) async {
      final s = sampleState()..recentColors = const [Color(0xFFFFF9E6)];
      await pumpApp(tester, ThemeStudio(initial: base), state: s, size: const Size(390, 2600));
      expect(find.text('Màu thẻ'), findsOneWidget);
      expect(find.text('Tự động'), findsNWidgets(2));
      await tester.tap(find.text('Màu thẻ'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Màu #FFF9E6').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn'));
      await tester.pumpAndSettle();
      expect(find.text('#FFF9E6'), findsOneWidget);
      expect(s.recentColors.first, const Color(0xFFFFF9E6));
      // Bản tối tự tạo nên thẻ tối cũng có màu.
      expect(find.text('Tự động'), findsNothing);
      await tester.tap(find.byTooltip('Về tự động').first);
      await tester.pumpAndSettle();
      expect(find.text('Tự động'), findsNWidgets(2));

      await tester.tap(find.text('Màu hoàn thành'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Màu #1C6EA4').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn'));
      await tester.pumpAndSettle();
      expect(find.text('#1C6EA4'), findsWidgets);

      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byTooltip('Phối ngẫu nhiên'));
        await tester.pumpAndSettle();
        expect(find.text('Màu đủ tương phản, chữ dễ đọc.'), findsOneWidget);
      }
      // Gợi ý màu nhấn hợp màu chính.
      await tester.tap(find.text('Bổ túc'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Cài đặt > Giao diện: chọn phông Nunito, xem trước đổi theo', (tester) async {
      final s = sampleState();
      await pumpApp(tester, const SettingsScreen(), state: s, size: const Size(390, 2400));
      await tester.scrollUntilVisible(find.text('Phông chữ'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Mẫu có sẵn'), findsOneWidget);
      await tester.ensureVisible(find.text('Nunito'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nunito'));
      await tester.pumpAndSettle();
      expect(s.fontId, 'nunito');
      final title = tester.widget<Text>(find.text('Hôm nay mình làm gì nhỉ?'));
      expect(title.style?.fontFamily, 'Nunito');
      expect(find.text('Nunito · Bo tròn, thân thiện'), findsOneWidget);
    });

    for (final f in appFonts) {
      testWidgets('phông ${f.name}: Cài đặt không tràn ở 320dp, chữ 200%', (tester) async {
        final s = sampleState()..fontId = f.id;
        await pumpApp(tester, const SettingsScreen(), state: s, size: const Size(320, 1400), textScale: 2);
        await tester.scrollUntilVisible(find.text('Hôm nay mình làm gì nhỉ?'), 300, scrollable: find.byType(Scrollable).first);
        await tester.ensureVisible(find.text('Hôm nay mình làm gì nhỉ?'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
