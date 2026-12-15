import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/planner_extra.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/screens/calendar_screen.dart';
import 'package:app_remind/screens/day_review.dart';
import 'package:app_remind/screens/garden_screen.dart';
import 'package:app_remind/screens/lists_screen.dart';
import 'package:app_remind/screens/notes_screen.dart';
import 'package:app_remind/screens/onboarding.dart';
import 'package:app_remind/screens/share_intake.dart';
import 'package:app_remind/screens/week_plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Màn hình mới của bản 6 ở 320 / 390 / 430, chữ 100% và 200%, sáng và tối.
AppState v6State({DateTime? now}) {
  final s = sampleState(now: now);
  final n = s.now;
  s
    ..lists = [
      TaskList(id: 1, name: 'Đồ án tốt nghiệp với tên rất dài để thử xuống dòng', icon: 'school', color: 0xFF7C6FE6, createdAt: n),
      TaskList(id: 2, name: 'Nhà', icon: 'home', color: 0xFF4FB59A, createdAt: n),
      TaskList(id: 3, name: 'Cũ', icon: 'star', color: 0xFFE8A0BF, archived: true, createdAt: n),
    ]
    ..tasks = [
      for (final t in s.tasks)
        t.id == 1
            ? t.copyWith(listId: 1, weekKey: weekKeyOf(n), extraReminders: const [1440, 60])
            : t.id == 3
                ? t.copyWith(listId: 2, topDay: dayKey(n))
                : t,
    ]
    ..reviews = [DayReview(day: dayKey(n.subtract(const Duration(days: 1))), note: 'Hôm qua học được nhiều', doneCount: 3, createdAt: n)]
    ..garden = [
      GardenPlant(id: 1, kind: 'mam', grownMin: plantGoalMinutes, plantedAt: n, completedAt: n),
      GardenPlant(id: 2, kind: 'hoa', grownMin: 60, plantedAt: n),
    ]
    ..notebookMeta = {'Gia đình': const NotebookMeta(name: 'Gia đình', icon: 'home', cover: 2)};
  return s;
}

void main() {
  final screens = <String, Widget Function()>{
    'Danh sách': () => const ListsScreen(),
    'Chi tiết danh sách': () => const ListDetail(listId: 1),
    'Kế hoạch tuần': () => const WeekPlanScreen(),
    'Tổng kết ngày': () => const DayReviewScreen(),
    'Khu vườn': () => const GardenScreen(),
    'Chào mừng': () => const Scaffold(body: Onboarding()),
    'Nhận chia sẻ': () => const Scaffold(
        body: ShareIntakeSheet(text: 'Đọc bài này trước buổi họp thứ Sáu nhé\nhttps://example.com/bai-viet-rat-dai/abc')),
    'Ghi chú': () => const Scaffold(body: NotesScreen()),
  };

  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        final name = 'rộng ${width.toInt()}, chữ ${(scale * 100).toInt()}%, ${dark ? 'tối' : 'sáng'}';
        testWidgets('Màn hình bản 6 không tràn: $name', (tester) async {
          for (final e in screens.entries) {
            await pumpApp(tester, e.value(), state: v6State(), size: Size(width, 640), textScale: scale, dark: dark);
            expect(tester.takeException(), isNull, reason: e.key);
            // Cuộn hết nội dung để kiểm tra phần dưới cũng không tràn.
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

  testWidgets('Nhận chia sẻ khi bàn phím mở: nút Lưu vẫn thấy được', (tester) async {
    await pumpApp(tester, const Scaffold(body: ShareIntakeSheet(text: 'Mua quà sinh nhật mẹ thứ Bảy')),
        state: v6State(), size: const Size(320, 640), textScale: 2, keyboard: 280);
    expect(find.text('Lưu thành việc'), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Lưu thành việc')).dy, lessThanOrEqualTo(640 - 280));
  });

  testWidgets('Lịch tuần: màn rộng là cột giờ, màn hẹp là danh sách', (tester) async {
    for (final w in [390.0, 800.0]) {
      await pumpApp(tester, const Scaffold(body: CalendarScreen()), state: v6State(), size: Size(w, 900));
      await tester.tap(find.text('Tuần'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(DragTarget<Task>).evaluate().isNotEmpty, w >= weekGridMinWidth, reason: 'rộng $w');
    }
  });

  testWidgets('Sổ ghi chú: biểu tượng, ảnh bìa và nút sửa (không cần vuốt)', (tester) async {
    await pumpApp(tester, const Scaffold(body: NotesScreen()), state: v6State(), size: const Size(390, 844));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Gia đình'));
    await tester.pumpAndSettle();
    expect(find.text('1 ghi chú'), findsOneWidget);
    await tester.tap(find.byTooltip('Đổi biểu tượng và ảnh bìa của sổ'));
    await tester.pumpAndSettle();
    expect(find.text('Ảnh bìa'), findsOneWidget);
    expect(find.text('Bạc hà'), findsOneWidget);
  });

  testWidgets('Tổng kết ngày không dời việc khi chưa bấm xác nhận', (tester) async {
    final s = v6State();
    final before = [for (final t in s.tasks) t.dueAt];
    await pumpApp(tester, const DayReviewScreen(), state: s, size: const Size(390, 844));
    expect([for (final t in s.tasks) t.dueAt], before);
  });
}
