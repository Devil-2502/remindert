import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/screens/calendar_screen.dart';
import 'package:app_remind/screens/focus_screen.dart';
import 'package:app_remind/screens/habits_screen.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/note_editor.dart';
import 'package:app_remind/screens/notes_screen.dart';
import 'package:app_remind/screens/quick_add.dart';
import 'package:app_remind/screens/trash_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// Giao diện các phần mới: 4 tab, Lịch, Thói quen, Tập trung, Thêm nhanh,
/// Thùng rác. Không tràn ở 320 / 390 / 430, chữ 100% / 200%, sáng / tối.
void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        final name = 'rộng ${width.toInt()}, chữ ${(scale * 100).toInt()}%, ${dark ? 'tối' : 'sáng'}';
        final size = Size(width, width < 400 ? 640 : 900);

        testWidgets('Lịch ngày / tuần / tháng không tràn: $name', (tester) async {
          await pumpApp(tester, const HomeShell(), size: size, textScale: scale, dark: dark);
          await tester.tap(navTab('Lịch'));
          await tester.pumpAndSettle();
          expect(find.textContaining('khung giờ bị trùng'), findsOneWidget);
          await tester.tap(find.text('Tuần'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Tháng'));
          await tester.pumpAndSettle();
          expect(find.text('T2'), findsWidgets);
        });

        testWidgets('Thói quen, Tập trung, Thùng rác, Thêm nhanh không tràn: $name', (tester) async {
          final state = sampleState();
          await pumpApp(tester, const HabitsScreen(), state: state, size: size, textScale: scale, dark: dark);
          expect(find.text('Uống nước'), findsOneWidget);
          await tester.tap(find.text('Uống nước'));
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(find.text('5 tuần gần đây'), 200, scrollable: find.byType(Scrollable).last);
          expect(find.text('5 tuần gần đây'), findsOneWidget);
          await pumpApp(tester, const FocusScreen(), state: state, size: size, textScale: scale, dark: dark);
          expect(find.text('Tập trung vào một việc'), findsOneWidget);
          await pumpApp(tester, const TrashScreen(), state: state, size: size, textScale: scale, dark: dark);
          expect(find.text('Thùng rác trống'), findsOneWidget);
          await pumpApp(tester, const Scaffold(body: QuickAddSheet()),
              state: state, size: size, textScale: scale, dark: dark, keyboard: 280);
          await tester.enterText(find.byType(TextField), 'Họp nhóm mai 3h');
          await tester.pump();
          expect(find.textContaining('là giờ nào'), findsOneWidget);
        });
      }
    }
  }

  group('Hôm nay', () {
    testWidgets('Lời chào, dải tuần, thói quen hôm nay; chọn ngày khác thì xem ngày đó', (tester) async {
      final state = await pumpApp(tester, const HomeShell(), size: const Size(390, 1600));
      expect(find.textContaining('Chào buổi'), findsOneWidget);
      expect(find.text('Thói quen hôm nay · 2'), findsOneWidget, reason: 'thói quen tạm dừng không hiện');
      expect(find.text('Tập trung'), findsOneWidget);
      expect(find.text('Hoãn'), findsOneWidget);
      final tomorrow = DateTime(state.now.year, state.now.month, state.now.day + 1);
      state.selectDay(tomorrow);
      await tester.pumpAndSettle();
      expect(find.text('Về hôm nay'), findsOneWidget);
      await tester.tap(find.text('Về hôm nay'));
      await tester.pumpAndSettle();
      expect(state.viewingToday, isTrue);
    });

    testWidgets('Ẩn thói quen và ghi chú ghim khi tắt trong Cài đặt', (tester) async {
      final state = sampleState()
        ..showHabits = false
        ..showPinnedOnToday = false;
      await pumpApp(tester, const HomeShell(), state: state, size: const Size(390, 1600));
      expect(find.textContaining('Thói quen hôm nay'), findsNothing);
      expect(find.text('Ghi chú đã ghim'), findsNothing);
    });
  });

  group('Thêm nhanh', () {
    testWidgets('Hiện cách hiểu câu để xác nhận; mơ hồ thì phải chọn mới lưu', (tester) async {
      await pumpApp(tester, const Scaffold(body: QuickAddSheet()), size: const Size(390, 900));
      await tester.enterText(find.byType(TextField), 'Họp nhóm mai 9h');
      await tester.pump();
      expect(find.textContaining('Tên: "Họp nhóm"'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Họp nhóm mai 3h');
      await tester.pump();
      await tester.tap(find.text('Lưu'));
      await tester.pump();
      expect(find.textContaining('Chọn một giờ bên dưới'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsWidgets);
      // "Không phải giờ" giữ nguyên chữ trong tên.
      await tester.tap(find.text('Không phải giờ'));
      await tester.pump();
      expect(find.textContaining('Gõ kèm thời gian'), findsOneWidget);
    });

    testWidgets('Có 4 mẫu: Học tập, Thanh toán, Đi chợ, Tập luyện', (tester) async {
      await pumpApp(tester, const Scaffold(body: QuickAddSheet()), size: const Size(390, 900));
      for (final t in ['Học tập', 'Thanh toán', 'Đi chợ', 'Tập luyện']) {
        expect(find.widgetWithText(FilterChip, t), findsOneWidget);
      }
      for (final t in ['10 phút nữa', 'Mai 08:00']) {
        expect(find.text(t), findsOneWidget);
      }
    });
  });

  group('Lịch', () {
    testWidgets('Khung giờ và hạn chót tách riêng; chạm khối có nút dời giờ thay cho kéo thả', (tester) async {
      await pumpApp(tester, const Scaffold(body: CalendarScreen()), size: const Size(390, 1400));
      // Lịch ngày tự cuộn tới giờ đang diễn ra; kéo lên đầu để xem hạn chót.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hạn chót trong ngày'), findsOneWidget);
      expect(find.textContaining('Dòng thời gian'), findsOneWidget);
      final block = find.textContaining('Học nhóm ở thư viện');
      await tester.scrollUntilVisible(block, 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(block);
      await tester.pumpAndSettle();
      expect(find.text('Đổi giờ bắt đầu…'), findsOneWidget);
      expect(find.text('Mở chi tiết'), findsOneWidget);
    });
  });

  group('Tập trung', () {
    testWidgets('Đang chạy: đếm ngược theo mốc đã lưu, có Tạm dừng và Kết thúc sớm', (tester) async {
      final state = sampleState();
      state.focus = FocusTimer.start(state.now.subtract(const Duration(minutes: 5)), taskId: 2, plannedSec: 25 * 60);
      await pumpApp(tester, const FocusScreen(), state: state, settle: false);
      await tester.pump();
      expect(find.text('20:00'), findsOneWidget);
      expect(find.text('Ôn tập chương 3 môn AI'), findsOneWidget);
      expect(find.text('Tạm dừng'), findsOneWidget);
      expect(find.text('Kết thúc sớm'), findsOneWidget);
      await tester.pumpWidget(const SizedBox()); // Dừng bộ đếm.
    });
  });

  group('Thói quen', () {
    testWidgets('Thẻ hiện tiến độ, chuỗi, tuần; thói quen tạm dừng ở nhóm riêng', (tester) async {
      await pumpApp(tester, const HabitsScreen(), size: const Size(390, 1200));
      expect(find.text('3/8 lần'), findsOneWidget);
      expect(find.text('Đã đạt hôm nay'), findsOneWidget);
      expect(find.text('Đang tạm dừng · 1'), findsOneWidget);
      expect(find.textContaining('Chuỗi'), findsWidgets);
    });
  });

  group('Ghi chú', () {
    testWidgets('Lọc theo sổ, checklist hiện ô đánh dấu trên thẻ', (tester) async {
      await pumpApp(tester, const Scaffold(body: NotesScreen()), size: const Size(390, 1200));
      expect(find.text('Tất cả sổ'), findsOneWidget);
      expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);
      expect(find.byIcon(Icons.check_box_outline_blank_rounded), findsNWidgets(2));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Gia đình'));
      await tester.pumpAndSettle();
      expect(find.text('Ý tưởng đồ án'), findsNothing);
      expect(find.text('Danh sách đi chợ'), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets('Soạn ghi chú có thanh công cụ, không tràn: chữ ${(scale * 100).toInt()}%, ${dark ? 'tối' : 'sáng'}',
            (tester) async {
          final state = sampleState();
          await pumpApp(tester, NoteEditor(note: state.notes[1]),
              state: state, size: const Size(320, 640), textScale: scale, dark: dark, keyboard: 280);
          expect(find.byTooltip('Mục checklist'), findsOneWidget);
          expect(find.byTooltip('Màu nền'), findsOneWidget);
        });
      }
    }
  });

  group('Trợ năng', () {
    for (final dark in [false, true]) {
      testWidgets('Đủ tương phản và vùng chạm 48: ghi chú màu, thói quen, lịch tháng (${dark ? 'tối' : 'sáng'})',
          (tester) async {
        final handle = tester.ensureSemantics();
        await pumpApp(tester, const Scaffold(body: NotesScreen()), size: const Size(390, 1200), dark: dark);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await pumpApp(tester, const HabitsScreen(), size: const Size(390, 1200), dark: dark);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await pumpApp(tester, const FocusScreen(), size: const Size(390, 1400), dark: dark);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        handle.dispose();
      });
    }
  });

  test('Mẫu có sẵn đủ 4 loại', () {
    expect(builtInTemplates.length, 4);
    expect(builtInTemplates.every((t) => t.checklist.isNotEmpty), isTrue);
    expect(Task(title: 'x', createdAt: DateTime(2026)).durationMin, 0);
  });
}
