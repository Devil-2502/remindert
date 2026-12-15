import 'dart:io';

import 'package:app_remind/data/companion_models.dart';
import 'package:app_remind/ui/cat.dart';
import 'package:app_remind/ui/pet_visual.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('BeVietnamPro');
  for (final f in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final bytes = await File('assets/fonts/BeVietnamPro-$f.ttf').readAsBytes();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('Bảng 8 nhân vật 3D Plush & Phòng 3D', (tester) async {
    const size = Size(720, 920);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final now = DateTime(2026, 12, 9);
    Pet make(String sp) => Pet(species: sp, name: sp, coat: coatsFor(sp).first.id, adoptedAt: now, growth: 80);

    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light, effects: false),
        home: Scaffold(
          backgroundColor: const Color(0xFFFBF8F3),
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Dàn 8 nhân vật ReminderT (3D Plush Studio + Rive-Ready)',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, fontFamily: appFont)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  alignment: WrapAlignment.spaceEvenly,
                  children: [
                    for (final sp in petSpecies)
                      Container(
                        width: 156,
                        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFE6E1F2)),
                        ),
                        child: Column(children: [
                          CatView(pet: make(sp.id), size: 112, animate: false, mood: CatMood.idle),
                          const SizedBox(height: 6),
                          Text(sp.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, fontFamily: appFont)),
                        ]),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text('Phòng nền 3D Studio (Sáng · Rừng tre · Cà phê · Đêm)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, fontFamily: appFont)),
                const SizedBox(height: 10),
                Expanded(
                  child: Row(
                    children: [
                      for (final (room, hour, dark, petSp) in [
                        ('room_cream', 10, false, 'capybara'),
                        ('room_bamboo', 10, false, 'panda'),
                        ('room_cozy_cafe', 15, false, 'fox'),
                        ('room_cream', 22, true, 'owl'),
                      ]) ...[
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: PetRoomBackdrop(
                                room: room,
                                plant: '',
                                dark: dark,
                                hour: hour,
                                child: Align(
                                  alignment: const Alignment(0, .75),
                                  child: CatView(pet: make(petSp), size: 96, animate: false),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ));
      // Precache WebP assets before golden capture.
      final ctx = tester.element(find.byType(Scaffold));
      for (final sp in petSpecies) {
        final p = plushAssetFor(sp.id, CatMood.idle);
        if (p != null) await precacheImage(AssetImage(p), ctx);
      }
      for (final r in ['room_morning', 'room_bamboo', 'room_cafe', 'room_night']) {
        await precacheImage(AssetImage('assets/rooms_3d/$r.webp'), ctx);
      }
    });
    await tester.pumpAndSettle();
    await expectLater(find.byType(Scaffold), matchesGoldenFile('shots/00_nhan_vat_moi.png'));
  });
}
