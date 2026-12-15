import 'package:app_remind/data/season.dart';
import 'package:app_remind/ui/palette.dart';
import 'package:app_remind/ui/panda_scenes.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:app_remind/ui/theme_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// 5.1 GĐ1: hệ thống giao diện 2.0.
void main() {
  group('Chủ đề màu', () {
    for (final p in appPalettes) {
      for (final b in Brightness.values) {
        test('${p.name} ${b.name}: tương phản đạt WCAG AA', () {
          final t = buildTheme(b, palette: p);
          final c = t.colorScheme;
          final st = t.extension<StatusColors>()!;
          // Chữ thường ≥ 4.5:1.
          expect(contrastRatio(c.onSurface, c.surface), greaterThanOrEqualTo(7));
          expect(contrastRatio(c.onSurface, c.surfaceContainerLow), greaterThanOrEqualTo(7));
          expect(contrastRatio(c.onSurfaceVariant, c.surface), greaterThanOrEqualTo(4.5));
          expect(contrastRatio(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5), reason: 'Chữ trên nút chính');
          expect(contrastRatio(c.primary, c.surface), greaterThanOrEqualTo(4.5), reason: 'Chữ màu chủ đạo trên nền');
          expect(contrastRatio(st.done, c.surfaceContainerLow), greaterThanOrEqualTo(4.5), reason: 'Màu "đã xong"');
          expect(contrastRatio(st.high, c.surfaceContainerLow), greaterThanOrEqualTo(4.5), reason: 'Màu ưu tiên');
          expect(contrastRatio(c.error, c.surfaceContainerLow), greaterThanOrEqualTo(4.5), reason: 'Màu lỗi');
          expect(contrastRatio(st.subtle, c.surfaceContainerLow), greaterThanOrEqualTo(4.5), reason: 'Chữ phụ');
        });
      }
    }

    test('chế độ tối: nền xám than, không đen tuyệt đối', () {
      for (final p in appPalettes) {
        final c = buildTheme(Brightness.dark, palette: p).colorScheme;
        expect(c.surface, isNot(const Color(0xFF000000)));
        expect(c.surface.computeLuminance(), greaterThan(0.005));
        expect(c.surface.computeLuminance(), lessThan(0.03));
      }
    });

    test('đỏ chỉ dành cho lỗi: màu nhấn của mọi chủ đề và mùa không phải đỏ', () {
      bool reddish(Color c) {
        final h = HSVColor.fromColor(c);
        return (h.hue < 12 || h.hue > 348) && h.saturation > .5;
      }

      for (final p in appPalettes) {
        expect(reddish(p.accent), isFalse, reason: p.name);
        expect(reddish(p.primary), isFalse, reason: p.name);
      }
      for (final s in Season.values) {
        final a = seasonAccent(s);
        if (a != null) expect(reddish(a.$1), isFalse, reason: seasonName(s));
      }
    });

    test('người nâng cấp giữ đúng màu đã chọn ở bản cũ', () {
      expect(paletteFromSeed(0xFF5B4BDB).id, 'indigo');
      expect(paletteFromSeed(0xFF2457C5).id, 'bien');
      expect(paletteFromSeed(0xFF13987A).id, 'tre');
      expect(paletteFromSeed(0xFFD8643C).id, 'dao');
      expect(paletteFromSeed(0xFF8A6FE8).id, 'lavender');
      expect(paletteFromSeed(0x12345678).id, 'indigo');
    });

    test('màu theo hình nền dùng màu hệ thống', () {
      final p = dynamicPalette(const Color(0xFF006A6A), const Color(0xFF4CDADA));
      expect(p.id, dynamicPaletteId);
      expect(buildTheme(Brightness.light, palette: p).colorScheme.primary, const Color(0xFF006A6A));
      expect(buildTheme(Brightness.dark, palette: p).colorScheme.primary, const Color(0xFF4CDADA));
    });

    test('chủ đề Đêm hiện tối khi đang theo hệ thống', () async {
      final s = sampleState()..paletteId = 'dem';
      expect(s.effectiveThemeMode, ThemeMode.dark);
      s.themeMode = ThemeMode.light;
      expect(s.effectiveThemeMode, ThemeMode.light);
    });

    test('bo góc và chữ số đều', () {
      final t = buildTheme(Brightness.light);
      final shape = (t.cardTheme.shape as RoundedRectangleBorder).borderRadius as BorderRadius;
      expect(shape.topLeft.x, inInclusiveRange(20, 24));
      expect(t.textTheme.bodyMedium!.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(t.textTheme.titleLarge!.fontFeatures, contains(const FontFeature.tabularFigures()));
    });
  });

  group('Chủ đề mùa', () {
    test('tự nhận mùa theo ngày âm / dương', () {
      expect(seasonFor(DateTime(2026, 12, 20)), Season.noel);
      expect(seasonFor(DateTime(2027, 2, 6)), Season.tet); // Mùng 1 Tết Đinh Mùi.
      expect(seasonFor(DateTime(2027, 1, 31)), Season.tet); // 23 tháng Chạp.
      expect(seasonFor(DateTime(2026, 9, 25)), Season.trungThu); // Rằm tháng 8.
      expect(seasonFor(DateTime(2026, 6, 1)), Season.none);
    });

    test('mặc định tắt; tự động chỉ khi người dùng bật', () {
      final noel = DateTime(2026, 12, 20);
      expect(resolveSeason(null, noel), Season.none);
      expect(resolveSeason('off', noel), Season.none);
      expect(resolveSeason('auto', noel), Season.noel);
      expect(resolveSeason('tet', noel), Season.tet);
    });

    test('mùa chỉ đổi màu nhấn, không đổi màu chủ đạo', () {
      final a = buildTheme(Brightness.light);
      final b = buildTheme(Brightness.light, season: Season.tet);
      expect(b.colorScheme.primary, a.colorScheme.primary);
      expect(b.extension<Brand>()!.accent, isNot(a.extension<Brand>()!.accent));
    });
  });

  group('Minh hoạ gấu trúc', () {
    for (final kind in PandaSceneKind.values) {
      testWidgets('${kind.name}: vẽ được ở sáng / tối, có nhãn cho TalkBack', (t) async {
        for (final dark in [false, true]) {
          await pumpApp(t, Center(child: PandaScene(kind: kind, semanticLabel: 'Gấu trúc')), dark: dark);
          expect(t.takeException(), isNull);
          expect(find.bySemanticsLabel('Gấu trúc'), findsOneWidget);
        }
      });
    }

    testWidgets('tắt nhân vật: hiện biểu tượng thay gấu trúc', (t) async {
      final s = sampleState()..showCompanion = false;
      await pumpApp(t, const Center(child: PandaScene(kind: PandaSceneKind.offline)), state: s);
      expect(find.byIcon(Icons.cloud_off_rounded), findsOneWidget);
      expect(find.byType(CustomPaint).evaluate().where((e) => (e.widget as CustomPaint).painter is PandaScenePainter), isEmpty);
    });

    test('lời chào đổi theo buổi', () {
      expect(greetingSceneFor(DateTime(2026, 12, 9, 7)), PandaSceneKind.morning);
      expect(greetingSceneFor(DateTime(2026, 12, 9, 20)), PandaSceneKind.evening);
      expect(greetingSceneFor(DateTime(2026, 12, 9, 2)), PandaSceneKind.evening);
    });
  });

  testWidgets('xem trước chủ đề: không tràn ở 320dp chữ 200%', (t) async {
    await pumpApp(
      t,
      ListView(children: [for (final p in appPalettes) ThemePreview(palette: p, season: Season.noel)]),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(t.takeException(), isNull);
  });
}
