import 'package:app_remind/data/models.dart';
import 'package:app_remind/screens/countdown_screen.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/lists_screen.dart';
import 'package:app_remind/screens/search_screen.dart';
import 'package:app_remind/ui/pill_tab_bar.dart';
import 'package:app_remind/screens/note_editor.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/screens/stats_screen.dart';
import 'package:app_remind/screens/task_editor.dart';
import 'package:app_remind/screens/task_tile.dart';
import 'package:app_remind/screens/tasks_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Bố cục không tràn ở bề rộng 320 / 390 / 430, chữ 100% và 200%, sáng / tối,
/// bàn phím mở, nội dung dài và danh sách nhiều việc. Lỗi tràn (RenderFlex
/// overflowed) làm bài kiểm thử thất bại.
void main() {
  Finder scrollable() => find.byType(Scrollable).first;

  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        final name = 'rộng ${width.toInt()}, chữ ${(scale * 100).toInt()}%, ${dark ? 'tối' : 'sáng'}';
        final size = Size(width, width < 400 ? 640 : 900);

        testWidgets('3 tab không tràn: $name', (tester) async {
          await pumpApp(tester, const HomeShell(), size: size, textScale: scale, dark: dark);
          await tester.scrollUntilVisible(find.text('TIẾP THEO'), 200, scrollable: scrollable());
          await tester.scrollUntilVisible(find.textContaining('Quá hạn ·'), 200, scrollable: scrollable());
          await tester.tap(navTab('Việc'));
          await tester.pumpAndSettle();
          final tasksList = find.byType(Scrollable).at(1);
          await tester.scrollUntilVisible(find.text('Chưa đặt lịch · 1'), 200, scrollable: tasksList);
          await tester.scrollUntilVisible(find.text('Đã xong · 1'), 200, scrollable: tasksList);
          // Kéo thêm một nhịp để tiêu đề "Đã xong · 1" nằm hẳn phía trên PillTabBar.
          await tester.drag(tasksList, const Offset(0, -160));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Đã xong · 1'));
          await tester.pumpAndSettle();
          await tester.tap(navTab('Ghi chú'));
          await tester.pumpAndSettle();
          expect(find.text('Ý tưởng đồ án'), findsOneWidget);
        });

        testWidgets('Màn sửa việc không tràn khi bàn phím mở: $name', (tester) async {
          final state = sampleState();
          await pumpApp(tester, TaskEditor(task: state.tasks[1]),
              state: state, size: size, textScale: scale, keyboard: 280, dark: dark);
          // Nút Lưu luôn thấy được phía trên bàn phím.
          expect(find.text('Lưu thay đổi'), findsOneWidget);
          final saveBottom = tester.getBottomLeft(find.text('Lưu thay đổi')).dy;
          expect(saveBottom, lessThanOrEqualTo(size.height - 280));
          // "Thêm chi tiết" tự mở vì việc có mô tả và checklist.
          await tester.scrollUntilVisible(find.text('Thêm mục checklist'), 200, scrollable: scrollable());
          expect(find.text('Thêm mục checklist'), findsOneWidget);
        });
      }
    }

    testWidgets('Cài đặt, thống kê, ghi chú không tràn: rộng ${width.toInt()}, chữ 200%', (tester) async {
      final size = Size(width, 640);
      await pumpApp(tester, const SettingsScreen(), size: size, textScale: 2);
      // 5.2: nhóm "Nhắc nhở" đứng đầu.
      expect(find.text('Nhắc nhở'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Theo hệ thống'), 400, scrollable: scrollable());
      await tester.scrollUntilVisible(find.text('Thông tin ứng dụng'), 800, scrollable: scrollable());
      await pumpApp(tester, const StatsScreen(), size: size, textScale: 2);
      final state = sampleState();
      await pumpApp(tester, NoteEditor(note: state.notes.first), state: state, size: size, textScale: 2, keyboard: 280);
      expect(find.text('Ý tưởng đồ án'), findsOneWidget);
    });

    testWidgets('Danh sách 80 việc cuộn mượt, không tràn: rộng ${width.toInt()}', (tester) async {
      await pumpApp(tester, const HomeShell(), state: sampleState(extraTasks: 80), size: Size(width, 640));
      await tester.tap(navTab('Việc'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Việc số 80'), 400, scrollable: find.byType(Scrollable).at(1));
      expect(find.text('Việc số 80'), findsOneWidget);
    });
  }

  group('Trạng thái chung', () {
    testWidgets('Chưa có việc nào: hướng dẫn và nút thêm việc', (tester) async {
      await pumpApp(tester, const HomeShell(), state: sampleState(empty: true));
      expect(find.text('Chưa có việc nào'), findsOneWidget);
      expect(find.text('Thêm việc đầu tiên'), findsOneWidget);
    });

    testWidgets('Đã xong hết việc hôm nay khác với chưa có việc', (tester) async {
      final now = DateTime(2026, 12, 8, 21);
      final s = sampleState(now: now, empty: true)
        ..tasks = [
          Task(id: 1, title: 'Xong rồi', dueAt: DateTime(2026, 12, 8, 9), done: true, completedAt: now, createdAt: now),
        ];
      await pumpApp(tester, const HomeShell(), state: s);
      expect(find.text('Đã xong hết việc hôm nay'), findsOneWidget);
      expect(find.text('1/1'), findsOneWidget);
    });

    testWidgets('Không tải được dữ liệu: có nút Thử lại', (tester) async {
      final s = sampleState(empty: true)..loadError = 'x';
      await pumpApp(tester, const HomeShell(), state: s);
      expect(find.text('Không tải được dữ liệu'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
    });

    testWidgets('Ghi chú: chưa có ghi chú khác với không tìm thấy', (tester) async {
      await pumpApp(tester, const HomeShell(), state: sampleState(empty: true));
      await tester.tap(navTab('Ghi chú'));
      await tester.pumpAndSettle();
      expect(find.text('Chưa có ghi chú nào'), findsOneWidget);

      await pumpApp(tester, const HomeShell());
      await tester.tap(navTab('Ghi chú'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'không có');
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy ghi chú'), findsOneWidget);
      await tester.tap(find.byTooltip('Xoá nội dung tìm').last);
      await tester.pumpAndSettle();
      expect(find.text('Ý tưởng đồ án'), findsOneWidget);
    });
  });

  Finder tasksList() => find.descendant(of: find.byType(TasksScreen), matching: find.byType(Scrollable)).last;
  Future<void> reveal(WidgetTester tester, Finder f) => tester.scrollUntilVisible(f, 200, scrollable: tasksList());

  group('Màn Việc', () {
    Future<void> openTasks(WidgetTester tester) async {
      await pumpApp(tester, const HomeShell());
      await tester.tap(navTab('Việc'));
      await tester.pumpAndSettle();
    }

    testWidgets('Tìm kiếm có nút xoá; không có kết quả thì có nút Bỏ lọc', (tester) async {
      await openTasks(tester);
      await tester.enterText(find.byType(TextField).at(0), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Không có việc nào khớp'), findsOneWidget);
      await tester.tap(find.text('Bỏ lọc'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Đọc sách'));
    });

    testWidgets('Nhóm Đã xong mặc định thu gọn', (tester) async {
      await openTasks(tester);
      await reveal(tester, find.text('Đã xong · 1'));
      expect(find.descendant(of: find.byType(TasksScreen), matching: find.text('Mua đồ ăn sáng', skipOffstage: false)), findsNothing);
    });

    testWidgets('Lọc ưu tiên hiện chip đang lọc và cách bỏ lọc', (tester) async {
      await openTasks(tester);
      await tester.tap(find.byTooltip('Lọc và sắp xếp'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Cao'));
      await tester.ensureVisible(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Áp dụng'));
      await tester.pumpAndSettle();
      expect(find.text('Ưu tiên cao'), findsWidgets); // Chip đang lọc + nhãn trên thẻ.
      expect(find.text('Đọc sách'), findsNothing);
      await tester.tap(find.text('Bỏ lọc'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('Đọc sách'));
    });

    testWidgets('Chọn nhiều việc: thanh thao tác Xong / Dời / Gắn nhãn / Xoá', (tester) async {
      await openTasks(tester);
      await reveal(tester, find.text('Đọc sách'));
      await tester.longPress(find.text('Đọc sách'));
      await tester.pumpAndSettle();
      expect(find.text('Đã chọn 1 việc'), findsOneWidget);
      for (final label in ['Xong', 'Dời', 'Gắn nhãn', 'Xoá']) {
        expect(find.bySemanticsLabel(label), findsWidgets);
      }
      await tester.tap(find.text('Chọn tất cả'));
      await tester.pumpAndSettle();
      expect(find.text('Đã chọn 8 việc'), findsOneWidget);
      await tester.tap(find.byTooltip('Thoát chế độ chọn'));
      await tester.pumpAndSettle();
      expect(find.byType(PillTabBar), findsOneWidget);
    });

    testWidgets('Xoá, nhân bản, dời lịch có trong menu, không cần vuốt', (tester) async {
      await openTasks(tester);
      await reveal(tester, find.byTooltip('Thêm thao tác cho "Đọc sách"'));
      await tester.tap(find.byTooltip('Thêm thao tác cho "Đọc sách"'));
      await tester.pumpAndSettle();
      for (final label in ['Đánh dấu xong', 'Dời lịch…', 'Sửa', 'Nhân bản', 'Chuyển vào thùng rác']) {
        expect(find.text(label), findsOneWidget);
      }
    });
  });

  group('Thẻ việc', () {
    testWidgets('Phân biệt hạn, giờ nhắc và giờ hoãn; quá hạn chỉ một cảnh báo', (tester) async {
      await pumpApp(tester, const HomeShell());
      await tester.tap(navTab('Việc'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hoãn nhắc đến'), findsOneWidget);
      expect(find.textContaining('Nhắc 23:00'), findsOneWidget); // Họp nhóm: hạn 23:30, nhắc trước 30 phút.
      expect(find.widgetWithText(TimeChip, '23:30'), findsOneWidget); // Giờ hạn dạng chip.
      expect(find.textContaining('Quá hạn 3 giờ'), findsOneWidget);
      expect(find.text('T2, T4'), findsOneWidget);
    });

    testWidgets('Nhãn cho trình đọc màn hình', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, const HomeShell());
      expect(tester.getSemantics(find.byTooltip('Đánh dấu xong').first),
          isSemantics(tooltip: 'Đánh dấu xong', isButton: true, hasTapAction: true));
      expect(find.bySemanticsLabel(RegExp('Tiến độ hôm nay: xong .* Chạm để xem cách tính')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Quá hạn · 1, đang mở, chạm để thu gọn')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Mọi nút chạm đủ 48 × 48', (tester) async {
      await pumpApp(tester, const HomeShell(), size: const Size(320, 640));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.tap(navTab('Việc'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('Chữ đủ tương phản ở chế độ sáng và tối', (tester) async {
      for (final dark in [false, true]) {
        await pumpApp(tester, const HomeShell(), dark: dark);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
    });
  });

  group('Màn thêm/sửa việc', () {
    testWidgets('Thiếu tên: lỗi hiện ngay dưới trường tên', (tester) async {
      await pumpApp(tester, const TaskEditor());
      await tester.tap(find.text('Lưu việc'));
      await tester.pumpAndSettle();
      expect(find.text('Hãy nhập tên việc'), findsOneWidget);
    });

    testWidgets('Có các lựa chọn nhanh và câu tóm tắt lịch', (tester) async {
      await pumpApp(tester, const TaskEditor());
      expect(find.text('10 phút nữa'), findsOneWidget);
      expect(find.text('1 giờ nữa'), findsOneWidget);
      expect(find.text('Ngày mai 08:00'), findsOneWidget);
      expect(find.text('Chưa đặt hạn nên sẽ không có lời nhắc.'), findsOneWidget);
      await tester.ensureVisible(find.text('1 giờ nữa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1 giờ nữa'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Nhắc lúc', skipOffstage: false), findsOneWidget);
    });

    testWidgets('Thoát khi có thay đổi: Lưu / Bỏ thay đổi / Tiếp tục sửa', (tester) async {
      await pumpApp(tester, Builder(
        builder: (context) => TextButton(onPressed: () => openTaskEditor(context, null), child: const Text('mở')),
      ));
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Việc dở');
      await tester.pump();
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      expect(find.text('Lưu thay đổi?'), findsOneWidget);
      expect(find.text('Bỏ thay đổi'), findsOneWidget);
      await tester.tap(find.text('Tiếp tục sửa'));
      await tester.pumpAndSettle();
      expect(find.text('Việc dở'), findsOneWidget);
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bỏ thay đổi'));
      await tester.pumpAndSettle();
      expect(find.text('mở'), findsOneWidget);
    });

    testWidgets('Thêm chi tiết đóng sẵn với việc mới, mở sẵn khi việc có chi tiết', (tester) async {
      await pumpApp(tester, const TaskEditor());
      expect(find.text('Mô tả', skipOffstage: false), findsNothing);
      final state = sampleState();
      await pumpApp(tester, TaskEditor(task: state.tasks[1]), state: state, size: const Size(400, 1400));
      expect(find.text('Chi tiết (3)', skipOffstage: false), findsOneWidget);
      expect(find.text('Mô tả', skipOffstage: false), findsOneWidget);
    });

    testWidgets('Bảng lặp: chọn thứ Hai và thứ Tư, mỗi 2 tuần', (tester) async {
      await pumpApp(tester, const TaskEditor());
      await tester.tap(find.text('Ngày mai 08:00'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lặp lại'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Hằng tuần'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tăng').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('mỗi 2 tuần'), findsOneWidget);
      await tester.tap(find.text('Ngày làm việc (T2–T6)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('các ngày làm việc'), findsOneWidget);
      await tester.tap(find.text('Sau số lần'));
      await tester.pumpAndSettle();
      expect(find.textContaining('tổng 10 lần'), findsOneWidget);
    });
  });

  group('Tinh chỉnh UI/UX 5.1+', () {
    testWidgets('HomeShell dùng PillTabBar khi rộng < 600 và NavigationRail khi rộng >= 600', (tester) async {
      await pumpApp(tester, const HomeShell(), size: const Size(390, 844));
      expect(find.byType(PillTabBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);

      await pumpApp(tester, const HomeShell(), size: const Size(800, 900));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(PillTabBar), findsNothing);
      await tester.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text('Ghi chú')));
      await tester.pumpAndSettle();
      expect(find.text('Ý tưởng đồ án'), findsOneWidget);
    });

    testWidgets('ListsScreen và CountdownScreen thu gọn FAB khi chữ 200%', (tester) async {
      await pumpApp(tester, const ListsScreen(), size: const Size(320, 640), textScale: 2);
      final listsFab = tester.widget<FloatingActionButton>(find.byType(FloatingActionButton));
      expect(listsFab.isExtended, isFalse);

      await pumpApp(tester, const CountdownScreen(), size: const Size(320, 640), textScale: 2);
      final countdownFab = tester.widget<FloatingActionButton>(find.byType(FloatingActionButton));
      expect(countdownFab.isExtended, isFalse);
    });

    testWidgets('Tìm kiếm toàn app không tràn ở 320px, chữ 200%, sáng và tối', (tester) async {
      for (final dark in [false, true]) {
        await pumpApp(tester, const SearchScreen(), size: const Size(320, 640), textScale: 2, dark: dark);
        expect(tester.takeException(), isNull);
        await tester.enterText(find.byType(TextField), 'hop');
        await tester.pumpAndSettle();
        expect(find.text('Họp nhóm đồ án'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  });
}
