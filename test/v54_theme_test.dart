import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/screens/theme_studio.dart';
import 'package:app_remind/ui/app_background.dart';
import 'package:app_remind/ui/color_picker.dart';
import 'package:app_remind/ui/custom_theme.dart';
import 'package:app_remind/ui/palette.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

/// 5.4 mục 1: chủ đề của tôi, bảng chọn màu, mã chia sẻ, ảnh nền.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final t = CustomTheme.derive(
    id: 'c_test',
    name: 'Rừng thông',
    primary: const Color(0xFF2E6B4F),
    accent: const Color(0xFFB7700B),
    background: const Color(0xFFF4F7F2),
  );

  group('Chủ đề của tôi: dữ liệu', () {
    test('tự tạo bản tối: màu chính sáng hơn, nền tối', () {
      expect(t.primaryDark.computeLuminance(), greaterThan(t.primary.computeLuminance()));
      expect(t.backgroundDark.computeLuminance(), lessThan(.05));
      expect(t.warnings, isEmpty);
      final p = t.toPalette();
      expect(p.id, 'c_test');
      expect(p.primaryFor(true), t.primaryDark);
    });

    test('lưu JSON và đọc lại; dữ liệu hỏng thì bỏ qua', () {
      final raw = CustomTheme.encodeList([t]);
      expect(CustomTheme.parseList(raw), [t]);
      expect(CustomTheme.parseList('[{"id":"x"}, 3]'), isEmpty);
      expect(CustomTheme.parseList('không phải json'), isEmpty);
    });

    test('mã chia sẻ: chép rồi nhập lại ra đúng màu, kể cả khi dán kèm chữ khác', () {
      final code = t.shareCode;
      expect(code, startsWith('RT2-'));
      final back = CustomTheme.fromShareCode('Thử chủ đề của mình nhé: $code', id: 'c_new')!;
      expect(back.id, 'c_new');
      expect(back.name, 'Rừng thông');
      expect(back.primary, t.primary);
      expect(back.backgroundDark, t.backgroundDark);
      expect(CustomTheme.fromShareCode('RT1-abc', id: 'c_x'), isNull);
      expect(CustomTheme.fromShareCode('xin chào', id: 'c_x'), isNull);
    });

    test('cảnh báo tương phản khi chọn màu khó đọc', () {
      final bad = t.copyWith(primary: const Color(0xFFFFE082), background: const Color(0xFF808080));
      expect(bad.warnings.length, greaterThanOrEqualTo(2));
    });

    test('mã màu: đọc #RGB, #RRGGBB, sai thì null', () {
      expect(parseHex('#5B4BDB'), const Color(0xFF5B4BDB));
      expect(parseHex('fff'), const Color(0xFFFFFFFF));
      expect(parseHex('#12'), isNull);
      expect(hexOf(const Color(0xFF0A0B0C)), '#0A0B0C');
    });
  });

  group('Lưu trong app', () {
    late Directory dir;
    setUp(() async {
      await AppDatabase.instance.close();
      dir = await Directory.systemTemp.createTemp('v54_theme');
      AppDatabase.pathOverride = '${dir.path}/test.db';
    });
    tearDown(() async {
      await AppDatabase.instance.close();
      await dir.delete(recursive: true);
    });

    test('thêm, dùng, nhập mã, xoá; mở lại app vẫn còn', () async {
      final s = AppState()..clock = (() => DateTime(2026, 12, 10, 9));
      await s.saveCustomTheme(t);
      expect(s.paletteId, 'c_test');
      expect(s.palette.primary, t.primary);
      final imported = await s.importThemeCode(t.copyWith(name: 'Bản sao').shareCode);
      expect(imported, isNotNull);
      expect(s.customThemes.length, 2);
      expect(await s.importThemeCode('sai'), isNull);

      final again = AppState()..clock = (() => DateTime(2026, 12, 10, 9));
      await again.load();
      expect(again.customThemes.length, 2);
      expect(again.paletteId, imported!.id);
      await again.deleteCustomTheme(imported.id);
      expect(again.paletteId, paletteIndigo.id, reason: 'xoá chủ đề đang dùng thì về mặc định');
    });

    test('ảnh nền: chép vào thư mục app, đổi ảnh thì xoá ảnh cũ, bỏ ảnh thì xoá tệp', () async {
      final s = AppState()..clock = (() => DateTime(2026, 12, 10, 9));
      await s.setBackgroundImage([1, 2, 3]);
      final first = s.bgImage!;
      expect(File(first).existsSync(), isTrue);
      s.clock = () => DateTime(2026, 12, 10, 10);
      await s.setBackgroundImage([4, 5], ext: 'png');
      expect(File(first).existsSync(), isFalse);
      await s.setBackgroundLook(dim: 50, blur: 8, all: true);
      final again = AppState();
      await again.load();
      expect((again.bgDim, again.bgBlur, again.bgAll), (50, 8, true));
      expect(again.bgImage, s.bgImage);
      await again.clearBackgroundImage();
      expect(File(s.bgImage!).existsSync(), isFalse);
    });

    test('màu riêng của sổ ghi chú', () async {
      final s = AppState();
      await s.setNotebookColor('Học tập', 0xFF2E6B4F);
      final again = AppState();
      await again.load();
      expect(again.notebookColors['Học tập'], 0xFF2E6B4F);
    });
  });

  group('Giao diện', () {
    testWidgets('Cài đặt có Chủ đề của tôi và Ảnh nền', (tester) async {
      final s = sampleState()..customThemes = [t];
      await pumpApp(tester, const SettingsScreen(), state: s, size: const Size(390, 2400));
      await tester.scrollUntilVisible(find.text('Tạo chủ đề'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Rừng thông'), findsOneWidget);
      expect(find.text('Nhập mã chủ đề'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Chọn ảnh'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Ảnh nền'), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('màn tạo chủ đề không tràn ở 320dp, chữ ${(scale * 100).toInt()}%', (tester) async {
        await pumpApp(tester, ThemeStudio(initial: t), size: const Size(320, 700), textScale: scale);
        expect(find.text('Màu chính'), findsOneWidget);
        await tester.ensureVisible(find.text('Màu chính'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Màu chính'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tự pha'));
        await tester.pumpAndSettle();
        expect(find.text('Sắc màu'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Chọn'), 200, scrollable: find.byType(Scrollable).last);
        await tester.tap(find.text('Chọn'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('đổi màu chính rồi lưu: chủ đề được dùng ngay, bản tối tự cập nhật', (tester) async {
      final s = sampleState();
      await pumpApp(tester, Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => openThemeStudio(c), child: const Text('Mở')))),
          state: s, size: const Size(390, 1600));
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Màu chính'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tự pha'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Mã màu'), '#B04A28');
      await tester.tap(find.text('Chọn'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Lưu và dùng'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Lưu và dùng'));
      await tester.pumpAndSettle();
      expect(s.customThemes.single.primary, const Color(0xFFB04A28));
      expect(s.customThemes.single.primaryDark, darkVariant(const Color(0xFFB04A28)));
      expect(s.paletteId, s.customThemes.single.id);
    });

    testWidgets('ảnh nền hỏng thì chỉ hiện màu nền, không lỗi', (tester) async {
      final s = sampleState()
        ..bgImage = '/khong/co/anh.jpg'
        ..bgBlur = 6;
      await pumpApp(tester, const Scaffold(body: AppBackground()), state: s);
      expect(tester.takeException(), isNull);
      expect(find.byType(Image), findsOneWidget);
      final theme = buildTheme(Brightness.light, imageBackground: true);
      expect(theme.scaffoldBackgroundColor, Colors.transparent);
    });
  });
}
