import 'dart:io';

import 'package:app_remind/data/companion_models.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/data/quick_parse.dart';
import 'package:app_remind/screens/focus_screen.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/quick_add.dart';
import 'package:app_remind/ui/cat.dart';
import 'package:app_remind/ui/note_format.dart';
import 'package:app_remind/ui/pet_visual.dart';
import 'package:app_remind/ui/plant.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'v6_layout_test.dart' show v6State;

void main() {
  final now = DateTime(2026, 12, 10, 9, 0);

  group('Offline Brain Dump parser', () {
    test('tách đoạn nhiều dòng và gạch đầu dòng kèm giờ tiếng Việt', () {
      final items = parseBrainDump('- 8h họp nhóm\n• 10h30 gửi báo cáo\n3. Chiều 4h đi siêu thị', now);
      expect(items.length, 3);
      expect(items[0].title, 'Họp nhóm');
      expect(items[0].due, isNotNull);
      expect(items[1].title, 'Gửi báo cáo');
      expect(items[2].title, 'Đi siêu thị');
    });

    test('tách theo dấu phẩy khi có nhiều mốc giờ', () {
      final items = parseBrainDump('9h họp sáng, 14h30 gọi khách, tối 9h đọc sách', now);
      expect(items.length, 3);
    });

    test('không tách nhầm danh sách mua sắm một việc', () {
      final items = parseBrainDump('Mua trứng, sữa, bánh mì', now);
      expect(items, isEmpty);
    });
  });

  group('Giao diện nâng cấp 3D, Mood Check-in & Focus Ambient', () {
    testWidgets('Check-in năng lượng trên Hôm nay hoạt động mượt', (tester) async {
      final state = withCat(v6State(now: now), name: 'Tròn');
      await pumpApp(tester, const HomeShell(), state: state);
      await tester.scrollUntilVisible(find.text('Hơi mệt'), 250, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Hơi mệt'));
      await tester.pumpAndSettle();
      expect(find.text('Hôm nay bạn thấy thế nào?'), findsOneWidget);

      await tester.tap(find.text('Hơi mệt'));
      await tester.pumpAndSettle();
      expect(state.todayMood, 'tired');
      expect(find.textContaining('Hôm nay hơi mệt'), findsOneWidget);
    });

    testWidgets('FocusScreen hiển thị dải âm thanh nền offline', (tester) async {
      final state = withCat(v6State(now: now), name: 'Tròn');
      await pumpApp(tester, const FocusScreen(), state: state);
      expect(find.text('Âm thanh nền (offline)'), findsOneWidget);
      expect(find.text('Mưa nhẹ'), findsOneWidget);
      expect(find.text('Rừng trúc'), findsOneWidget);

      await tester.tap(find.text('Mưa nhẹ'));
      await tester.pump();
      expect(state.focusAmbient, 'rain');
    });

    testWidgets('Thú 3D đeo phụ kiện thật và cây 3D render không lỗi', (tester) async {
      final panda = Pet(
        id: 1,
        species: 'panda',
        name: 'Tròn',
        coat: 'p_classic',
        adoptedAt: now,
        accessory: 'acc_nonla',
      );
      await pumpApp(
        tester,
        Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CatView(pet: panda, mood: CatMood.happy, size: 160, animate: false),
                const Plant(kind: 'sprout', growth: 0.65, size: 140),
              ],
            ),
          ),
        ),
        state: v6State(now: now),
      );
      expect(tester.takeException(), isNull);
    });

    test('Đủ 8/8 loài × 4 dáng 3D (32/32) và đủ 3/3 chậu cây 3D tồn tại', () {
      for (final sp in ['panda', 'cat', 'fox', 'capybara', 'otter', 'rabbit', 'dog', 'owl']) {
        for (final mood in [CatMood.idle, CatMood.happy, CatMood.sleep, CatMood.focus]) {
          final path = plushAssetFor(sp, mood);
          expect(path, isNotNull, reason: '$sp/$mood');
          expect(File(path!).existsSync(), isTrue, reason: path);
        }
      }
      for (final plant in ['plant_sprout.webp', 'plant_lavender.webp', 'plant_peach.webp']) {
        expect(File('assets/plants_3d/$plant').existsSync(), isTrue, reason: plant);
      }
    });

    test('Bưu thiếp Nhà thú chúc đúng theo buổi trong ngày', () {
      final panda = Pet(id: 1, species: 'panda', name: 'Tròn', coat: 'p_classic', adoptedAt: now);
      expect(dailyPostcardLine(panda, done: 1, focusMin: 0, hour: 8), contains('ngày mới'));
      expect(dailyPostcardLine(panda, done: 1, focusMin: 0, hour: 14), contains('buổi chiều'));
      expect(dailyPostcardLine(panda, done: 1, focusMin: 0, hour: 22), contains('ngon giấc'));
    });

    test('todoProgress đếm đúng tiến độ checklist trong ghi chú', () {
      final p = todoProgress('# Mua đồ\n- [x] Sữa\n- [ ] Bánh mì\n- [x] Trứng');
      expect(p.done, 2);
      expect(p.total, 3);
      expect(todoProgress('Ghi chú thường không có checklist').total, 0);
    });

    testWidgets('QuickAdd có nút quét chữ từ ảnh (OCR offline)', (tester) async {
      await pumpApp(tester, const Scaffold(body: QuickAddSheet()), state: v6State(now: now));
      expect(find.byTooltip('Quét ảnh lịch / tin nhắn (offline)'), findsOneWidget);
    });

    testWidgets('Chế độ Bàn học StandBy toàn màn hình hiển thị đồng hồ và thú 3D', (tester) async {
      final state = withCat(v6State(now: now), name: 'Tròn');
      state.focus = FocusTimer.start(now, plannedSec: 25 * 60);
      await pumpApp(tester, const ImmersiveFocusScreen(), state: state, size: const Size(844, 390));
      expect(find.text('BÀN HỌC STANDBY'), findsOneWidget);
      expect(find.text('25:00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
