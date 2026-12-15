// Bảng mẫu nhân vật gấu trúc: chính diện, 3/4, 7 biểu cảm, 3 giai đoạn,
// 5 màu lông, phụ kiện, đồ mới và phòng mới.
// Chạy: flutter test tool/panda_sheet_test.dart --update-goldens
import 'dart:io';

import 'package:app_remind/data/companion_models.dart';
import 'package:app_remind/ui/cat.dart';
import 'package:app_remind/ui/panda.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _fonts() async {
  Future<ByteData> read(String path) async => ByteData.view((await File(path).readAsBytes()).buffer);
  final app = FontLoader('BeVietnamPro');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    app.addFont(read('assets/fonts/BeVietnamPro-$w.ttf'));
  }
  await app.load();
}

void main() {
  setUpAll(_fonts);
  testWidgets('Bảng gấu trúc', (tester) async {
    tester.view.physicalSize = const Size(1500, 2700);
    tester.view.devicePixelRatio = 2;
    final at = DateTime(2026, 12, 8);
    Pet pet({int growth = 80, String coat = 'p_classic', String acc = '', String toy = 'toy_ball'}) =>
        Pet(species: 'panda', name: 'Tròn', coat: coat, adoptedAt: at, growth: growth, accessory: acc, toy: toy, room: 'room_bamboo');
    Widget label(String s, {Color c = const Color(0xFF3E3266)}) =>
        Text(s, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'BeVietnamPro', fontSize: 11, color: c));
    Widget cell(Widget art, String s, {Color c = const Color(0xFF3E3266)}) =>
        Column(mainAxisSize: MainAxisSize.min, children: [art, label(s, c: c)]);
    Widget row(String title, List<Widget> c, {Color bg = const Color(0xFFFBF8F3), Color fg = const Color(0xFF3E3266)}) => Container(
        color: bg,
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontFamily: 'BeVietnamPro', fontWeight: FontWeight.w700, fontSize: 13, color: fg)),
          SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceEvenly, spacing: 6, runSpacing: 4, children: c)),
        ]));
    Widget view(PandaView v, {double size = 150}) => SizedBox.square(
        dimension: size, child: CustomPaint(painter: PandaPainter(pet(growth: 250), CatMood.idle, view: v)));
    const moodNames = ['Chờ', 'Vui', 'Tập trung', 'Ngủ', 'Chơi', 'Ăn', 'Chúc mừng'];
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, effects: false),
      home: Material(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          row('Bé gấu trúc ôm cây tre · ReminderT 5.0', [
            cell(view(PandaView.front), 'Chính diện'),
            cell(view(PandaView.threeQuarter), 'Nghiêng 3/4'),
            cell(CatView(pet: pet(growth: 0), size: 120, animate: false), 'Gấu con'),
            cell(CatView(pet: pet(growth: 80), size: 120, animate: false), 'Gấu đang lớn'),
            cell(CatView(pet: pet(growth: 250), size: 120, animate: false), 'Gấu trưởng thành'),
          ]),
          row('7 biểu cảm', [
            for (var i = 0; i < CatMood.values.length; i++)
              cell(CatView(pet: pet(), mood: CatMood.values[i], size: 100, animate: false), moodNames[i]),
          ]),
          row('5 màu lông', [
            for (final c in pandaCoats) cell(CatView(pet: pet(coat: c.id), size: 110, animate: false), c.name),
          ]),
          row('Phụ kiện', [
            for (final a in ['', 'acc_nonla', 'acc_panda_scarf', 'acc_leaf_bow'])
              cell(CatView(pet: pet(growth: 250, acc: a), size: 120, animate: false), a.isEmpty ? 'Không đeo' : itemById(a)!.name),
          ]),
          row('Vật phẩm mới', [
            for (final i in shopItems.where((i) => i.species == 'panda' || const {'toy_ball', 'toy_swing', 'toy_pinwheel', 'room_bamboo', 'room_lotus', 'room_moon', 'plant_bamboo', 'plant_lucky', 'plant_grove'}.contains(i.id)))
              SizedBox(width: 62, child: cell(ItemArt(i, size: 52), i.name)),
          ]),
          row('Nền tối', [
            for (final m in CatMood.values) CatView(pet: pet(coat: 'p_lavender', acc: 'acc_leaf_bow'), mood: m, size: 96, animate: false),
          ], bg: const Color(0xFF12162A), fg: Colors.white),
          SizedBox(
            height: 190,
            child: Row(children: [
              for (final r in ['room_bamboo', 'room_lotus', 'room_moon'])
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: CustomPaint(
                      painter: RoomPainter(room: r, plant: 'plant_grove', dark: false),
                      child: Align(alignment: const Alignment(0, .9), child: CatView(pet: pet(growth: 250, acc: 'acc_nonla'), size: 110, animate: false)),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byType(Material).first, matchesGoldenFile('shots/00_gau_truc.png'));
  });
}
