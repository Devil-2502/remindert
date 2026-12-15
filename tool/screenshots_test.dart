// Chụp ảnh các màn hình chính với phông chữ thật (Be Vietnam Pro + Material Icons).
// Chạy: flutter test tool/screenshots_test.dart --update-goldens
import 'dart:io';

import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/screens/calendar_screen.dart';
import 'package:app_remind/screens/day_review.dart';
import 'package:app_remind/screens/companion_corner.dart';
import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/companion_db.dart';
import 'package:app_remind/screens/lists_screen.dart';
import 'package:app_remind/screens/notes_screen.dart';
import 'package:app_remind/screens/onboarding.dart';
import 'package:app_remind/screens/share_intake.dart';
import 'package:app_remind/screens/week_plan.dart';
import 'package:app_remind/screens/focus_screen.dart';
import 'package:app_remind/screens/habits_screen.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/note_editor.dart';
import 'package:app_remind/screens/quick_add.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/screens/task_editor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers.dart';
import '../test/v6_layout_test.dart' show v6State;

Future<void> _loadFonts() async {
  Future<ByteData> read(String path) async => ByteData.view((await File(path).readAsBytes()).buffer);
  final app = FontLoader('BeVietnamPro');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    app.addFont(read('assets/fonts/BeVietnamPro-$w.ttf'));
  }
  await app.load();
  final dir = '${Platform.environment['FLUTTER_ROOT'] ?? '/home/user/flutter'}/bin/cache/artifacts/material_fonts';
  await (FontLoader('MaterialIcons')..addFont(read('$dir/MaterialIcons-Regular.otf'))).load();
}

void main() {
  setUpAll(() async {
    await _loadFonts();
  });
  final now = DateTime(2026, 12, 8, 11, 40);
  const phone = Size(390, 844);
  AppState cat({int growth = 84}) => withCat(v6State(now: now), growth: growth);

  Future<void> shot(WidgetTester tester, String name, {bool settle = true}) async {
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
    debugDisableShadows = true;
  }

  // Vẽ bóng thật thay cho viền đen của chế độ kiểm thử.
  setUp(() => debugDisableShadows = false);

  testWidgets('01 Hôm nay', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: phone, dpr: 2);
    await shot(t, '01_hom_nay');
  });
  testWidgets('02 Hôm nay tối', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: phone, dpr: 2, dark: true);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await shot(t, '02_hom_nay_toi_cuon');
  });
  testWidgets('03 Thêm nhanh', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: phone, dpr: 2);
    await t.tap(find.byIcon(Icons.add_rounded));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Họp nhóm mai 9h');
    await shot(t, '03_them_nhanh');
  });
  testWidgets('04 Thêm nhanh mơ hồ', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: phone, dpr: 2);
    await t.tap(find.byIcon(Icons.add_rounded));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Gọi cho thầy mai 3h');
    await t.pumpAndSettle();
    await t.tap(find.text('Lưu'));
    await shot(t, '04_them_nhanh_hoi_lai');
  });
  testWidgets('05 Việc', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: phone, dpr: 2);
    await t.tap(navTab('Việc'));
    await shot(t, '05_viec');
  });
  testWidgets('06 Lịch ngày', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: phone, dpr: 2);
    await t.tap(navTab('Lịch'));
    await t.pumpAndSettle();
    await t.drag(find.descendant(of: find.byType(CalendarScreen), matching: find.byType(Scrollable)).first, const Offset(0, -900));
    await shot(t, '06_lich_ngay');
  });
  testWidgets('07 Lịch tuần', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: phone, dpr: 2);
    await t.tap(navTab('Lịch'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tuần'));
    await shot(t, '07_lich_tuan');
  });
  testWidgets('08 Lịch tháng tối', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now, extraTasks: 12), size: phone, dpr: 2, dark: true);
    await t.tap(navTab('Lịch'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tháng'));
    await shot(t, '08_lich_thang_toi');
  });
  testWidgets('09 Thói quen', (t) async {
    await pumpApp(t, const HabitsScreen(), state: sampleState(now: now), size: phone, dpr: 2);
    await shot(t, '09_thoi_quen');
  });
  testWidgets('10 Chi tiết thói quen', (t) async {
    await pumpApp(t, const HabitDetail(habitId: 1), state: sampleState(now: now), size: phone, dpr: 2);
    await shot(t, '10_chi_tiet_thoi_quen');
  });
  testWidgets('11 Tập trung', (t) async {
    final s = sampleState(now: now);
    s.focus = FocusTimer.start(now.subtract(const Duration(minutes: 7, seconds: 25)), taskId: 2, plannedSec: 25 * 60);
    await pumpApp(t, const FocusScreen(), state: s, size: phone, dpr: 2, settle: false);
    await shot(t, '11_tap_trung', settle: false);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('12 Ghi chú', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: phone, dpr: 2);
    await t.tap(navTab('Ghi chú'));
    await shot(t, '12_ghi_chu');
  });
  testWidgets('13 Soạn ghi chú tối', (t) async {
    final s = sampleState(now: now);
    await pumpApp(t, NoteEditor(note: s.notes[1]), state: s, size: phone, dpr: 2, dark: true);
    await shot(t, '13_soan_ghi_chu_toi');
  });
  testWidgets('14 Cài đặt', (t) async {
    await pumpApp(t, const SettingsScreen(), state: sampleState(now: now), size: phone, dpr: 2);
    await shot(t, '14_cai_dat');
  });
  testWidgets('15 Màu Mint, hiển thị gọn', (t) async {
    final s = sampleState(now: now)
      ..themeSeed = 0xFF13987A
      ..compact = true;
    await pumpApp(t, const HomeShell(), state: s, size: phone, dpr: 2);
    await t.tap(navTab('Việc'));
    await shot(t, '15_mint_gon');
  });
  testWidgets('16 Rộng 320, chữ 200%', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: const Size(320, 640), dpr: 2, textScale: 2);
    await shot(t, '16_320_chu_200');
  });
  testWidgets('17 Lịch 320, chữ 200%', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now), size: const Size(320, 640), dpr: 2, textScale: 2);
    await t.tap(navTab('Lịch'));
    await t.pumpAndSettle();
    await t.drag(find.descendant(of: find.byType(CalendarScreen), matching: find.byType(Scrollable)).first, const Offset(0, -1200));
    await shot(t, '17_lich_320_chu_200');
  });
  testWidgets('18 Thêm nhanh 320 bàn phím', (t) async {
    await pumpApp(t, const Scaffold(body: QuickAddSheet()),
        state: sampleState(now: now), size: const Size(320, 640), dpr: 2, textScale: 1.3, keyboard: 260);
    await t.enterText(find.byType(TextField), 'Đóng tiền điện thứ 6 tuần sau');
    await shot(t, '18_them_nhanh_320');
  });
  testWidgets('19 Trống', (t) async {
    await pumpApp(t, const HomeShell(), state: sampleState(now: now, empty: true), size: phone, dpr: 2);
    await shot(t, '19_trong');
  });
  testWidgets('20 Sửa khung giờ', (t) async {
    final s = sampleState(now: now);
    await pumpApp(t, TaskEditor(task: s.tasks[7]), state: s, size: phone, dpr: 2);
    await shot(t, '20_sua_khung_gio');
  });
  testWidgets('21 Danh sách / dự án', (t) async {
    await pumpApp(t, const ListsScreen(), state: v6State(now: now), size: phone, dpr: 2);
    await shot(t, '21_danh_sach');
  });
  testWidgets('22 Chi tiết danh sách tối', (t) async {
    await pumpApp(t, const ListDetail(listId: 1), state: v6State(now: now), size: phone, dpr: 2, dark: true);
    await shot(t, '22_chi_tiet_danh_sach_toi');
  });
  testWidgets('23 Kế hoạch tuần', (t) async {
    await pumpApp(t, const WeekPlanScreen(), state: v6State(now: now), size: phone, dpr: 2);
    await shot(t, '23_ke_hoach_tuan');
  });
  testWidgets('24 Tổng kết ngày', (t) async {
    await pumpApp(t, const DayReviewScreen(), state: v6State(now: now), size: phone, dpr: 2);
    await shot(t, '24_tong_ket_ngay');
  });
  testWidgets('25 Vườn cây trong Góc đồng hành', (t) async {
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.garden), state: cat(), size: phone, dpr: 2);
    await shot(t, '25_vuon_cay');
  });
  testWidgets('26 Chào mừng', (t) async {
    await pumpApp(t, const Scaffold(body: SafeArea(child: Onboarding())), state: v6State(now: now), size: phone, dpr: 2);
    await shot(t, '26_chao_mung');
  });
  testWidgets('27 Nhận chia sẻ', (t) async {
    await pumpApp(
        t,
        const Scaffold(
            body: SafeArea(
                child: ShareIntakeSheet(text: 'Đọc bài này trước buổi họp 3 giờ chiều mai\nhttps://example.com/bai-viet'))),
        state: v6State(now: now),
        size: phone,
        dpr: 2);
    await shot(t, '27_nhan_chia_se');
  });
  testWidgets('28 Lịch tuần màn rộng', (t) async {
    await pumpApp(t, const HomeShell(), state: v6State(now: now), size: const Size(900, 700), dpr: 1.5);
    await t.tap(find.descendant(of: find.byType(NavigationRail), matching: find.text('Lịch')));
    await t.pumpAndSettle();
    await t.tap(find.text('Tuần'));
    await shot(t, '28_lich_tuan_rong');
  });
  testWidgets('29 Sổ ghi chú', (t) async {
    await pumpApp(t, const Scaffold(body: SafeArea(child: NotesScreen())), state: v6State(now: now), size: phone, dpr: 2);
    await t.tap(find.widgetWithText(ChoiceChip, 'Gia đình'));
    await shot(t, '29_so_ghi_chu');
  });
  testWidgets('30 Danh sách tối, chữ 200%', (t) async {
    await pumpApp(t, const ListsScreen(), state: v6State(now: now), size: const Size(320, 640), dpr: 2, textScale: 2, dark: true);
    await shot(t, '30_danh_sach_320_chu_200_toi');
  });

  // ---- Bản 7: Góc đồng hành ----
  testWidgets('31 Nhà mèo', (t) async {
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.pet), state: cat(), size: phone, dpr: 2);
    await shot(t, '31_nha_meo');
  });
  testWidgets('32 Bộ sưu tập', (t) async {
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.collection), state: cat(), size: phone, dpr: 2);
    await shot(t, '32_bo_suu_tap');
  });
  testWidgets('33 Nhận nuôi', (t) async {
    final s = v6State(now: now)
      ..companionMode = 'pet'
      ..effects = false;
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.pet), state: s, size: phone, dpr: 2);
    await shot(t, '33_nhan_nuoi');
  });
  testWidgets('34 Chọn bạn đồng hành', (t) async {
    final s = v6State(now: now)..companionMode = '';
    await pumpApp(t, const CompanionCornerScreen(), state: s, size: phone, dpr: 2);
    await shot(t, '34_chon_ban_dong_hanh');
  });
  testWidgets('35 Hôm nay có mèo', (t) async {
    await pumpApp(t, const HomeShell(), state: cat(), size: phone, dpr: 2);
    await shot(t, '35_hom_nay_co_meo');
  });
  testWidgets('36 Tập trung cùng mèo', (t) async {
    final s = cat();
    s.focus = FocusTimer.start(now.subtract(const Duration(minutes: 9, seconds: 20)), plannedSec: 1500);
    await pumpApp(t, const FocusScreen(), state: s, size: phone, dpr: 2, settle: false);
    await shot(t, '36_tap_trung_cung_meo', settle: false);
  });
  testWidgets('37 Tổng kết ngày có mèo', (t) async {
    await pumpApp(t, const DayReviewScreen(), state: cat(), size: phone, dpr: 2);
    await shot(t, '37_tong_ket_ngay');
  });
  testWidgets('38 Cài đặt Góc đồng hành', (t) async {
    await pumpApp(t, const SettingsScreen(), state: cat(), size: phone, dpr: 2);
    await t.scrollUntilVisible(find.text('Hiện Góc đồng hành'), 300, scrollable: find.byType(Scrollable).first);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -40));
    await shot(t, '38_cai_dat_dong_hanh');
  });
  testWidgets('39 Nhà mèo tối', (t) async {
    final s = withCat(v6State(now: DateTime(2026, 12, 8, 22, 40)));
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.pet), state: s, size: phone, dpr: 2, dark: true);
    await shot(t, '39_nha_meo_toi');
  });
  testWidgets('40 Nhà mèo 320 chữ 200%', (t) async {
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.pet), state: cat(), size: const Size(320, 640), dpr: 2, textScale: 2);
    await t.drag(find.byType(Scrollable).last, const Offset(0, -420));
    await shot(t, '40_nha_meo_320_chu_200');
  });
  testWidgets('41 Bộ sưu tập 320 chữ 200% tối', (t) async {
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.collection), state: cat(),
        size: const Size(320, 640), dpr: 2, textScale: 2, dark: true);
    await shot(t, '41_bo_suu_tap_320_chu_200_toi');
  });
  testWidgets('42 Mèo trưởng thành, chúc mừng', (t) async {
    final s = cat(growth: 230);
    s.companion = CompanionData(
        pet: s.pet!.copyWith(stageSeen: 1, accessory: 'acc_crown', room: 'room_lavender'),
        balance: 12,
        owned: s.companion.owned,
        milestones: s.companion.milestones);
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.pet), state: s, size: phone, dpr: 2);
    await shot(t, '42_truong_thanh_chuc_mung');
  });
  testWidgets('43 Cách nhận Hạt nắng', (t) async {
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.pet), state: cat(), size: phone, dpr: 2);
    await t.tap(find.byType(SeedBalance));
    await shot(t, '43_cach_nhan_hat_nang');
  });
  testWidgets('44 Thiếu Hạt nắng', (t) async {
    final s = cat();
    s.companion = CompanionData(pet: s.pet, balance: 2, owned: const {});
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.collection), state: s, size: phone, dpr: 2);
    await shot(t, '44_thieu_hat_nang');
  });
  testWidgets('45 Nhà mèo rộng 430', (t) async {
    await pumpApp(t, const CompanionCornerScreen(initialTab: CornerTab.pet), state: cat(), size: const Size(430, 932), dpr: 2);
    await shot(t, '45_nha_meo_430');
  });
}
