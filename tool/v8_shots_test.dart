// Ảnh màn hình các phần mới của ReminderT 5.0 (GĐ4–5).
// Chạy: flutter test tool/v8_shots_test.dart --update-goldens
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/countdown.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/v8_db.dart';
import 'package:app_remind/screens/alarm_screen.dart';
import 'package:app_remind/screens/countdown_screen.dart';
import 'package:app_remind/screens/day_review.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/plan_templates.dart';
import 'package:app_remind/screens/search_screen.dart';
import 'package:app_remind/screens/stats_screen.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/screens/task_editor.dart';
import 'package:app_remind/data/planner_extra.dart';
import 'package:app_remind/online/ai.dart';
import 'package:app_remind/online/sharing.dart';
import 'package:app_remind/online/sync.dart';
import 'package:app_remind/screens/ai_breakdown.dart';
import 'package:app_remind/screens/online_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers.dart';
import '../test/online_fakes.dart';

Future<void> _loadFonts() async {
  Future<ByteData> read(String path) async => ByteData.view((await File(path).readAsBytes()).buffer);
  final app = FontLoader('BeVietnamPro');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    app.addFont(read('assets/fonts/BeVietnamPro-$w.ttf'));
  }
  await app.load();
  final dir = '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter'}/bin/cache/artifacts/material_fonts';
  await (FontLoader('MaterialIcons')..addFont(read('$dir/MaterialIcons-Regular.otf'))).load();
}

void main() {
  setUpAll(_loadFonts);
  final now = DateTime(2026, 12, 9, 9, 40);
  const phone = Size(390, 844);

  AppState v8() {
    final s = sampleState(now: now);
    s.tasks = [
      ...s.tasks,
      Task(id: 20, title: 'Nhận kết quả xét nghiệm', createdAt: now),
      Task(id: 21, title: 'Đặt lịch tái khám', dueAt: DateTime(2026, 12, 10, 9), createdAt: now),
      Task(id: 22, title: 'Uống thuốc buổi tối', dueAt: DateTime(2026, 12, 9, 20), alarm: true, createdAt: now),
      Task(id: 23, title: 'Dọn bàn học', createdAt: now),
      Task(id: 24, title: 'Viết thiệp sinh nhật', createdAt: now),
    ];
    s.deps = {21: {20}};
    s.countdowns = [
      Countdown(id: 1, name: 'Sinh nhật mẹ', icon: 'cake', year: 1970, month: 3, day: 10, lunar: true, remind: const [7], createdAt: now),
      Countdown(id: 2, name: 'Thi cuối kỳ', icon: 'school', year: 2026, month: 12, day: 22, yearly: false, createdAt: now),
      Countdown(id: 3, name: 'Giỗ ông nội', icon: 'flower', month: 11, day: 20, lunar: true, createdAt: now),
      Countdown(id: 4, name: 'Noel', icon: 'celebration', month: 12, day: 25, createdAt: now),
    ];
    s.recentSearches = ['hop nhom', 'bao cao', 'thuoc'];
    return s;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
    debugDisableShadows = true;
  }

  setUp(() => debugDisableShadows = false);

  testWidgets('50 Tìm kiếm', (t) async {
    await pumpApp(t, const SearchScreen(), state: v8(), size: phone, dpr: 2);
    await shot(t, '50_tim_kiem_gan_day');
    debugDisableShadows = false;
    await t.enterText(find.byType(TextField).first, 'hop');
    await shot(t, '51_tim_kiem_ket_qua');
  });
  testWidgets('52 Kế hoạch mẫu', (t) async {
    await pumpApp(t, PlanEditorScreen(template: builtInPlans[1]), state: v8(), size: phone, dpr: 2);
    await shot(t, '52_ke_hoach_on_thi');
  });
  testWidgets('53 Đếm ngược', (t) async {
    await pumpApp(t, const CountdownScreen(), state: v8(), size: phone, dpr: 2);
    await shot(t, '53_dem_nguoc');
    debugDisableShadows = false;
    await t.tap(find.text('Sinh nhật mẹ'));
    await shot(t, '54_dem_nguoc_am_lich');
  });
  testWidgets('55 Báo thức', (t) async {
    final s = v8()..effects = false;
    await pumpApp(t, const AlarmScreen(taskId: 22), state: s, size: phone, dpr: 2, dark: true);
    await shot(t, '55_bao_thuc_toi');
  });
  testWidgets('56 Lịch có khay chưa xếp', (t) async {
    await pumpApp(t, const HomeShell(), state: v8(), size: phone, dpr: 2);
    await t.tap(navTab('Lịch'));
    await t.pumpAndSettle();
    await shot(t, '56_lich_khay_chua_xep');
  });
  testWidgets('57 Việc chờ việc khác', (t) async {
    final s = v8();
    await pumpApp(t, TaskEditor(task: s.taskById(21)), state: s, size: phone, dpr: 2);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -260));
    await shot(t, '57_sua_viec_cho_bao_thuc');
  });
  testWidgets('58 Hôm nay có đếm ngược', (t) async {
    await pumpApp(t, const HomeShell(), state: v8(), size: phone, dpr: 2);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await shot(t, '58_hom_nay_dem_nguoc');
  });
  testWidgets('59 Gom việc cuối ngày', (t) async {
    await pumpApp(t, const DayReviewScreen(), state: v8(), size: phone, dpr: 2);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await shot(t, '59_gom_viec_cuoi_ngay');
  });
  testWidgets('60 320px chữ 200%', (t) async {
    await pumpApp(t, const CountdownScreen(), state: v8(), size: const Size(320, 640), dpr: 2, textScale: 2);
    await shot(t, '60_dem_nguoc_320_chu_200');
  });

  AppState withHistory() {
    final s = v8();
    final done = <Task>[];
    var id = 300;
    for (var d = 0; d < 30; d++) {
      final day = DateTime(2026, 12, 9 - d);
      for (var k = 0; k < (d * 7 + 3) % 5; k++) {
        done.add(Task(id: id++, title: 'Việc $id', done: true, completedAt: DateTime(day.year, day.month, day.day, 9 + k * 2), createdAt: day));
      }
    }
    s.tasks = [...s.tasks, ...done];
    s.habits = [Habit(id: 1, name: 'Đọc sách', daysMask: 1 | 4 | 16, target: 1, createdAt: DateTime(2026, 11, 1))];
    s.habitLogs = {
      1: {for (var d = 0; d < 30; d += 2) dayKey(DateTime(2026, 12, 9 - d)): 1},
    };
    s.focusSessions = [
      for (var d = 0; d < 10; d++)
        FocusSession(startedAt: DateTime(2026, 12, 9 - d, 9), endedAt: DateTime(2026, 12, 9 - d, 9, 25), plannedSec: 1500, actualSec: 1500, completed: true),
    ];
    return s;
  }

  testWidgets('61 Thống kê tuần', (t) async {
    await pumpApp(t, const StatsScreen(), state: withHistory(), size: phone, dpr: 2);
    await shot(t, '61_thong_ke_tuan');
    debugDisableShadows = false;
    await t.tap(find.text('Tháng'));
    await shot(t, '62_thong_ke_thang');
  });
  testWidgets('63 Ngày nhẹ nhàng', (t) async {
    final s = v8();
    s.setGentleToday(true).ignore();
    await pumpApp(t, const HomeShell(), state: s, size: phone, dpr: 2);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -160));
    await shot(t, '63_ngay_nhe_nhang');
  });

  testWidgets('64 Đăng nhập', (t) async {
    final s = v8();
    await attachOnline(s);
    await pumpApp(t, const OnlineScreen(), state: s, size: phone, dpr: 2);
    await shot(t, '64_dang_nhap');
  });
  testWidgets('65 Tài khoản và đồng bộ', (t) async {
    final s = v8();
    final svc = await attachOnline(s, signedIn: true);
    svc.conflictCount = 1;
    await pumpApp(t, const OnlineScreen(), state: s, size: phone, dpr: 2, dark: true);
    await shot(t, '65_dong_bo_toi');
  });
  testWidgets('66 Sửa ở hai nơi', (t) async {
    const c = SyncConflict(
      tbl: 'tasks',
      uid: 'x',
      local: {'title': 'Gọi mẹ hỏi thăm', 'description': 'Nhớ hỏi chuyện đi khám mắt'},
      remote: {'title': 'Gọi mẹ lúc 8 giờ tối', 'done': 1},
      remoteChangedAt: 1,
    );
    await pumpApp(
        t,
        Scaffold(
            appBar: AppBar(title: const Text('Sửa ở hai nơi')),
            body: ListView(padding: const EdgeInsets.all(16), children: [ConflictCard(conflict: c, onPick: (_) {})])),
        state: v8(),
        size: phone,
        dpr: 2);
    await shot(t, '66_sua_o_hai_noi');
  });
  testWidgets('67 Chia sẻ danh sách', (t) async {
    final s = v8()..lists = [TaskList(id: 1, name: 'Nhà chung', color: 0xFF4FB59A, createdAt: DateTime(2026))];
    await attachOnline(s, signedIn: true);
    s.sharedLists = {1: sharedInfo(ShareRole.owner)};
    await pumpApp(t, const Scaffold(body: SafeArea(child: ShareSheet(listId: 1, listName: 'Nhà chung'))), state: s, size: phone, dpr: 2);
    await shot(t, '67_chia_se_danh_sach');
  });
  testWidgets('68 Chia nhỏ bằng AI', (t) async {
    await pumpApp(
        t,
        Scaffold(
            body: SafeArea(
                child: AiStepsSheet(
                    load: () async => [
                          StepDraft('Liệt kê các mục trong đề cương', 10),
                          StepDraft('Đọc lại slide chương 1 đến 3', 40),
                          StepDraft('Làm 10 câu trắc nghiệm ôn tập', 25),
                          StepDraft('Ghi lại câu chưa hiểu để hỏi nhóm', 5),
                        ]))),
        state: v8(),
        size: phone,
        dpr: 2);
    await shot(t, '68_chia_nho_ai');
  });
}
