import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/planner_extra.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/pickers.dart';
import 'package:app_remind/screens/quick_add.dart';
import 'package:app_remind/screens/task_tile.dart';
import 'package:app_remind/ui/pill_tab_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// GĐ2 (5.1): Hôm nay dạng bento, thẻ việc mới, thanh tab viên thuốc,
/// menu nhanh, chip nhập nhanh và tô sáng phần thời gian đã hiểu.
void main() {
  group('Chip nhập nhanh', () {
    test('Buổi sáng: Hôm nay (+1 giờ), Tối nay, Mai, 10 phút nữa', () {
      final c = quickAddChips(DateTime(2026, 12, 9, 9, 10));
      expect(c.map((e) => e.$1).toList(), ['Hôm nay 10:10', 'Tối nay 20:00', 'Mai 08:00', '10 phút nữa']);
      expect(c[1].$2, DateTime(2026, 12, 9, 20));
      expect(c[2].$2, DateTime(2026, 12, 10, 8));
    });

    test('Tối muộn: không còn "Tối nay", "Hôm nay" không nhảy sang ngày mai', () {
      final c = quickAddChips(DateTime(2026, 12, 9, 23, 20));
      final labels = c.map((e) => e.$1).toList();
      expect(labels.any((l) => l.startsWith('Tối nay')), isFalse);
      expect(labels.any((l) => l.startsWith('Hôm nay')), isFalse);
      expect(labels, contains('Mai 08:00'));
    });
  });

  testWidgets('Tô sáng phần thời gian đã hiểu trong ô nhập', (tester) async {
    final c = ParsedHighlightController()
      ..text = 'Họp nhóm mai 9h'
      ..highlight = 'mai 9h'
      ..color = Colors.red;
    late TextSpan span;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (ctx) {
      span = c.buildTextSpan(context: ctx, withComposing: false);
      return const SizedBox();
    })));
    final parts = span.children!.cast<TextSpan>();
    expect(parts.map((p) => p.text), ['Họp nhóm ', 'mai 9h', '']);
    expect(parts[1].style?.color, Colors.red);
  });

  group('Hôm nay bento', () {
    testWidgets('Đầu trang có ngày âm, thẻ TIẾP THEO có Xong / Hoãn / Tập trung', (tester) async {
      await pumpApp(tester, const HomeShell(), size: const Size(390, 1400));
      expect(find.textContaining(' âm'), findsWidgets);
      expect(find.text('TIẾP THEO'), findsOneWidget);
      for (final b in ['Xong', 'Hoãn', 'Tập trung']) {
        expect(find.text(b), findsWidgets);
      }
      await tester.scrollUntilVisible(find.text('Thói quen hôm nay · 2'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Thói quen hôm nay · 2'), findsOneWidget);
    });

    testWidgets('Chế độ "Chỉ việc tiếp theo" bật/tắt và được lưu', (tester) async {
      final s = await pumpApp(tester, const HomeShell(), size: const Size(390, 1400));
      await tester.tap(find.byTooltip('Chỉ việc tiếp theo'));
      await tester.pumpAndSettle();
      expect(s.nextOnly, isTrue);
      expect(find.text('TIẾP THEO'), findsOneWidget);
      expect(find.textContaining('Xem cả ngày'), findsOneWidget);
      expect(find.text('Còn lại hôm nay'), findsNothing);
      await tester.tap(find.textContaining('Xem cả ngày'));
      await tester.pumpAndSettle();
      expect(s.nextOnly, isFalse);
    });

    testWidgets('Nhóm "Đã xong" thu gọn được, nhớ trạng thái', (tester) async {
      final s = sampleState()..doneGroupOpen = true;
      await pumpApp(tester, const HomeShell(), state: s, size: const Size(390, 3000));
      expect(find.text('Mua đồ ăn sáng'), findsOneWidget);
      await tester.tap(find.text('Đã xong · 1'));
      await tester.pumpAndSettle();
      expect(s.doneGroupOpen, isFalse);
      expect(find.text('Mua đồ ăn sáng'), findsNothing);
    });
  });

  group('Thanh tab viên thuốc', () {
    testWidgets('4 tab + nút thêm ở giữa; nhấn giữ mở menu nhanh', (tester) async {
      await pumpApp(tester, const HomeShell());
      for (final t in ['Hôm nay', 'Việc', 'Lịch', 'Ghi chú']) {
        expect(navTab(t), findsOneWidget);
      }
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tap(navTab('Ghi chú'));
      await tester.pumpAndSettle();
      expect(find.byType(PillTabBar), findsOneWidget);
      await tester.tap(navTab('Hôm nay'));
      await tester.pumpAndSettle();
      await tester.longPress(find.bySemanticsLabel('Thêm việc mới'));
      await tester.pumpAndSettle();
      expect(find.text('Thêm nhanh'), findsOneWidget);
      for (final t in ['Việc', 'Ghi chú', 'Đếm ngược', 'Giọng nói']) {
        expect(find.descendant(of: find.byType(BottomSheet), matching: find.text(t)), findsOneWidget);
      }
    });

    testWidgets('Chữ 200%: ẩn nhãn tab nhưng trình đọc màn hình vẫn đọc', (tester) async {
      await pumpApp(tester, const HomeShell(), size: const Size(320, 640), textScale: 2);
      expect(navTab('Lịch'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Thẻ việc mới', () {
    testWidgets('Dải màu danh sách, ưu tiên = chấm + chữ, ô tích tròn lớn', (tester) async {
      final s = sampleState()
        ..lists = [TaskList(id: 9, name: 'Đồ án', color: 0xFFE07A5F, createdAt: DateTime(2026))];
      s.tasks = [
        for (final t in s.tasks) t.id == 3 ? t.copyWith(listId: 9, priority: Priority.high) : t,
      ];
      await pumpApp(tester, Scaffold(body: TaskTile(task: s.tasks.firstWhere((t) => t.id == 3))), state: s);
      expect(find.byType(RoundCheck), findsOneWidget);
      expect(find.byType(PriorityDot), findsOneWidget);
      expect(find.text('Ưu tiên cao'), findsOneWidget);
      final strip = tester.widgetList<Container>(find.byType(Container)).where((c) {
        final d = c.decoration;
        return d is BoxDecoration && d.color == const Color(0xFFE07A5F);
      });
      expect(strip, isNotEmpty);
      expect(tester.getSize(find.byTooltip('Đánh dấu xong')).width, greaterThanOrEqualTo(48));
    });

    testWidgets('Báo thức và ghi chú là biểu tượng nhỏ có nhãn đọc', (tester) async {
      final handle = tester.ensureSemantics();
      final s = sampleState();
      await pumpApp(tester, Scaffold(body: TaskTile(task: s.tasks.firstWhere((t) => t.id == 2))), state: s);
      expect(find.byTooltip('Có ghi chú'), findsOneWidget);
      handle.dispose();
    });
  });
}
