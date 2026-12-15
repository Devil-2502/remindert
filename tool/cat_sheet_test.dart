// Bảng nhân vật bé mèo: 3 giai đoạn × 5 màu lông, 7 trạng thái, phụ kiện, phòng.
// Chạy: flutter test tool/cat_sheet_test.dart --update-goldens
import 'package:app_remind/data/companion_models.dart';
import 'package:app_remind/ui/cat.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Bảng bé mèo', (tester) async {
    tester.view.physicalSize = const Size(1400, 1950);
    tester.view.devicePixelRatio = 2;
    final at = DateTime(2026, 12, 8);
    Pet pet({int growth = 0, String coat = 'cam', String acc = '', String toy = 'toy_yarn'}) =>
        Pet(name: 'Mochi', coat: coat, adoptedAt: at, growth: growth, accessory: acc, toy: toy);
    Widget row(List<Widget> c, {Color bg = const Color(0xFFFBF8F3)}) => Container(
        color: bg,
        padding: const EdgeInsets.all(6),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: c));
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light, effects: false),
      home: Column(children: [
        for (final g in [0, 80, 250])
          row([for (final c in catCoats) CatView(pet: pet(growth: g, coat: c.id), size: 120, animate: false)]),
        row([for (final m in CatMood.values) CatView(pet: pet(growth: 80), mood: m, size: 96, animate: false)]),
        row([
          for (final a in ['acc_bow', 'acc_bell', 'acc_scarf', 'acc_beanie', 'acc_crown'])
            CatView(pet: pet(growth: 250, coat: 'xam', acc: a), size: 120, animate: false),
        ]),
        row([for (final i in shopItems) ItemArt(i, size: 40)]),
        row([for (final m in CatMood.values) CatView(pet: pet(growth: 0, coat: 'muc', acc: 'acc_bell'), mood: m, size: 96, animate: false)],
            bg: const Color(0xFF12162A)),
        SizedBox(
          height: 160,
          child: Row(children: [
            for (final r in ['room_cream', 'room_mint', 'room_lavender', 'room_peach'])
              Expanded(child: CustomPaint(painter: RoomPainter(room: r, plant: 'plant_monstera', dark: false), child: const SizedBox.expand())),
          ]),
        ),
      ]),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byType(Column).first, matchesGoldenFile('shots/00_be_meo.png'));
  });
}
