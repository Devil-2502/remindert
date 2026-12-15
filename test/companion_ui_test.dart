import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/companion_models.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/screens/companion_corner.dart';
import 'package:app_remind/screens/day_review.dart';
import 'package:app_remind/screens/focus_screen.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/ui/cat.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'v6_layout_test.dart' show v6State;

/// Giao diện Góc đồng hành: không tràn ở 320/390/430, chữ 100/200%, sáng/tối;
/// tắt nhân vật không ảnh hưởng chức năng; hoạt ảnh tôn trọng tuỳ chọn.
void main() {
  final now = DateTime(2026, 12, 8, 11, 40);
  AppState cat({int growth = 84, String name = 'Mochi'}) => withCat(v6State(now: now), growth: growth, name: name);

  final screens = <String, (Widget Function(), AppState Function())>{
    'Nhà thú': (() => const CompanionCornerScreen(initialTab: CornerTab.pet), cat),
    'Mèo tên dài, trưởng thành': (() => const CompanionCornerScreen(initialTab: CornerTab.pet), () => cat(growth: 900, name: 'Bánh Bao Đường Phèn Á')),
    'Bộ sưu tập': (() => const CompanionCornerScreen(initialTab: CornerTab.collection), cat),
    'Vườn cây': (() => const CompanionCornerScreen(initialTab: CornerTab.garden), cat),
    'Nhận nuôi': (() => const CompanionCornerScreen(initialTab: CornerTab.pet), () => v6State(now: now)..companionMode = 'pet'..effects = false),
    'Chọn bạn đồng hành': (() => const CompanionCornerScreen(), () => v6State(now: now)..companionMode = ''),
    'Hôm nay có mèo': (() => const HomeShell(), cat),
    'Tổng kết ngày': (() => const DayReviewScreen(), cat),
    'Cài đặt': (() => const SettingsScreen(), cat),
  };

  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        final name = 'rộng ${width.toInt()}, chữ ${(scale * 100).toInt()}%, ${dark ? 'tối' : 'sáng'}';
        testWidgets('Góc đồng hành không tràn: $name', (tester) async {
          for (final e in screens.entries) {
            final (screen, state) = e.value;
            await pumpApp(tester, screen(), state: state(), size: Size(width, 640), textScale: scale, dark: dark);
            expect(tester.takeException(), isNull, reason: e.key);
            final scrollables = find.byType(Scrollable);
            if (scrollables.evaluate().isNotEmpty) {
              await tester.fling(scrollables.first, const Offset(0, -3000), 3000);
              await tester.pumpAndSettle();
            }
            expect(tester.takeException(), isNull, reason: e.key);
          }
        });
      }
    }
  }

  testWidgets('Nhà thú có đủ: tên, giai đoạn, tiến độ, 4 thao tác, lối vào bộ sưu tập', (tester) async {
    await pumpApp(tester, const CompanionCornerScreen(initialTab: CornerTab.pet), state: cat());
    expect(find.text('Mochi'), findsOneWidget);
    expect(find.textContaining('Mèo đang lớn'), findsWidgets);
    expect(find.textContaining('còn 116 điểm để thành mèo trưởng thành'), findsOneWidget);
    for (final label in ['Chơi', 'Món thưởng', 'Trang phục', 'Trang trí']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.textContaining('Bộ sưu tập ·'), findsOneWidget);
  });

  testWidgets('Vuốt ve chỉ đổi biểu cảm, không cộng Hạt nắng, không mở hộp thoại', (tester) async {
    final s = cat();
    await pumpApp(tester, const CompanionCornerScreen(initialTab: CornerTab.pet), state: s);
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byType(CatView).first);
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(s.companion.balance, 42);
    expect(find.byType(Dialog), findsNothing);
    final cv = tester.widget<CatView>(find.byType(CatView).first);
    expect(cv.mood, CatMood.happy);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.widget<CatView>(find.byType(CatView).first).mood, isNot(CatMood.happy));
  });

  testWidgets('Bộ sưu tập phân biệt Mua / Đã sở hữu / Đang dùng / khoá', (tester) async {
    await pumpApp(tester, const CompanionCornerScreen(initialTab: CornerTab.collection), state: cat(), size: const Size(430, 3000));
    expect(find.text('Tháo ra'), findsWidgets); // Khăn đang đeo, chậu cây đang đặt.
    expect(find.text('Dùng'), findsWidgets); // Nơ hồng đã sở hữu.
    expect(find.text('Mua · 20'), findsOneWidget); // Vòng cổ chuông.
    expect(find.textContaining('Mở khi mèo trưởng thành'), findsWidgets); // Vòng hoa.
    expect(find.text('Thiếu 3'), findsNothing);
  });

  testWidgets('Tắt Góc đồng hành: Hôm nay không có nhân vật hay thẻ, việc vẫn đủ', (tester) async {
    final s = cat()..cornerVisible = false;
    await pumpApp(tester, const HomeShell(), state: s);
    expect(find.byType(CompanionPreview), findsNothing);
    expect(find.byType(CatView), findsNothing);
    expect(find.text('Họp nhóm đồ án'), findsWidgets);
  });

  testWidgets('Ẩn nhân vật trên Hôm nay và Tập trung theo cài đặt', (tester) async {
    final s = cat()
      ..charOnToday = false
      ..charOnFocus = false;
    await pumpApp(tester, const HomeShell(), state: s);
    expect(find.descendant(of: find.byType(CustomScrollView).first, matching: find.byType(CatView)), findsNothing);
    s.focus = FocusTimer.start(now, plannedSec: 1500);
    await pumpApp(tester, const FocusScreen(), state: s, settle: false);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CatView), findsNothing);
  });

  testWidgets('Tập trung: mèo đọc sách, nhỏ hơn đồng hồ', (tester) async {
    final s = cat();
    s.focus = FocusTimer.start(now, plannedSec: 1500);
    await pumpApp(tester, const FocusScreen(), state: s, settle: false);
    await tester.pump(const Duration(milliseconds: 300));
    final cv = tester.widget<CatView>(find.byType(CatView));
    expect(cv.mood, CatMood.focus);
    expect(tester.getSize(find.byType(CatView)).width, lessThan(tester.getSize(find.byType(CircularProgressIndicator).first).width));
  });

  testWidgets('Hoạt ảnh: chạy khi bật hiệu ứng, dừng khi giảm chuyển động hoặc bị che', (tester) async {
    final pet = Pet(name: 'M', adoptedAt: now);
    Future<void> pumpCat({required bool reduce, bool ticker = true}) async {
      final s = sampleState(now: now)..effects = true;
      await pumpApp(
          tester,
          MediaQuery(
            data: MediaQueryData(disableAnimations: reduce),
            child: TickerMode(enabled: ticker, child: Scaffold(body: CatView(pet: pet))),
          ),
          state: s,
          settle: false);
      await tester.pump(const Duration(milliseconds: 100));
    }

    await pumpCat(reduce: false);
    expect(tester.hasRunningAnimations, isTrue);
    await pumpCat(reduce: true);
    expect(tester.hasRunningAnimations, isFalse);
    await pumpCat(reduce: false, ticker: false);
    expect(tester.hasRunningAnimations, isFalse);
  });

  test('Tên hiển thị có dấu và giới hạn độ dài', () {
    expect(cleanPetName('  Bơ  Sữa  '), 'Bơ Sữa');
    expect(cleanPetName('Nguyễn Thị Mèo Ú Nần Nẫn'), isNull); // 24 ký tự > 20.
  });
}
