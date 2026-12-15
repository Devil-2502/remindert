import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/companion_db.dart';
import 'package:app_remind/data/companion_models.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/ui/pill_tab_bar.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Dữ liệu mẫu cho kiểm thử giao diện, gồm nội dung dài và nhiều trạng thái.
AppState sampleState({DateTime? now, int extraTasks = 0, bool empty = false}) {
  final n = now ?? DateTime.now();
  DateTime at(int dayOffset, int h, [int m = 0]) => DateTime(n.year, n.month, n.day + dayOffset, h, m);
  final s = AppState()
    ..loading = false
    ..clock = (() => n);
  if (empty) return s;
  s
    ..tagInfos = const [
      TagInfo(name: 'Học tập', color: 0xFF2457C5),
      TagInfo(name: 'Cá nhân rất dài để thử xuống dòng', color: 0xFF2F7D4F),
    ]
    ..tasks = [
      Task(
          id: 1,
          title: 'Nộp báo cáo môn Xử lý ảnh và trình bày kết quả thực nghiệm trước hội đồng',
          dueAt: n.subtract(const Duration(hours: 3)),
          priority: Priority.high,
          tag: 'Học tập',
          createdAt: n),
      Task(
          id: 2,
          title: 'Ôn tập chương 3 môn AI',
          description: 'Đọc lại slide và làm bài tập cuối chương',
          dueAt: n.add(const Duration(minutes: 40)),
          rule: RepeatRule(kind: Repeat.weekly, weekdays: weekdayBit(1) | weekdayBit(3)),
          repeatAnchor: n.add(const Duration(minutes: 40)),
          remindBefore: 15,
          tag: 'Cá nhân rất dài để thử xuống dòng',
          snoozedUntil: n.add(const Duration(minutes: 10)),
          createdAt: n),
      Task(id: 3, title: 'Họp nhóm đồ án', dueAt: at(0, 23, 30), remindBefore: 30, createdAt: n),
      Task(id: 4, title: 'Gọi điện cho mẹ', dueAt: at(3, 19), rule: const RepeatRule(kind: Repeat.daily),
          repeatAnchor: at(3, 19), createdAt: n),
      Task(id: 5, title: 'Đọc sách', createdAt: n),
      Task(id: 6, title: 'Mua đồ ăn sáng', dueAt: at(0, 0, 1), done: true, completedAt: n, createdAt: n),
      // Hai khung giờ trùng nhau (hiện trên Lịch).
      Task(id: 7, title: 'Học nhóm ở thư viện', dueAt: n.add(const Duration(hours: 2)), durationMin: 90, createdAt: n),
      Task(id: 8, title: 'Gọi khách hàng', dueAt: n.add(const Duration(hours: 2, minutes: 30)), durationMin: 60, createdAt: n),
      for (var i = 0; i < extraTasks; i++)
        Task(id: 100 + i, title: 'Việc số ${i + 1}', dueAt: at(1 + i % 20, 8 + i % 10), createdAt: n),
    ]
    ..subtasks = {
      2: const [
        Subtask(id: 1, taskId: 2, title: 'Đọc slide', done: true),
        Subtask(id: 2, taskId: 2, title: 'Làm bài tập'),
      ],
    }
    ..habits = [
      Habit(id: 1, name: 'Uống nước', icon: 'water', target: 8, reminderMinute: 9 * 60, createdAt: n.subtract(const Duration(days: 20))),
      Habit(
          id: 2,
          name: 'Đọc sách tiếng Anh trước khi đi ngủ thật đều đặn',
          icon: 'book',
          color: 0xFF13987A,
          kind: HabitKind.minutes,
          target: 20,
          createdAt: n.subtract(const Duration(days: 20))),
      Habit(id: 3, name: 'Chạy bộ', icon: 'run', paused: true, createdAt: n.subtract(const Duration(days: 20))),
    ]
    ..habitLogs = {
      1: {dayKey(n): 3, dayKey(n.subtract(const Duration(days: 1))): 8, dayKey(n.subtract(const Duration(days: 2))): 8},
      2: {dayKey(n): 25},
    }
    ..notes = [
      Note(
          id: 1,
          title: 'Ý tưởng đồ án',
          content: 'Nhận diện biển số xe bằng YOLO rồi OCR. Thử thêm dữ liệu ban đêm và trời mưa.',
          pinned: true,
          tag: 'Học tập',
          updatedAt: n),
      Note(
          id: 2,
          title: 'Danh sách đi chợ',
          content: '# Siêu thị\n- [x] Sữa\n- [ ] Trứng\n- [ ] Bánh mì\n- Rau cải, cà chua',
          color: 1,
          notebook: 'Gia đình',
          updatedAt: n),
      Note(id: 3, title: 'Mật khẩu wifi nhà bà', content: 'Hỏi lại bác Tư', updatedAt: n.subtract(const Duration(days: 2))),
    ];
  return s;
}

/// Bơm [home] với kích thước, cỡ chữ, bàn phím và chế độ màu cho trước.
Future<AppState> pumpApp(
  WidgetTester tester,
  Widget home, {
  AppState? state,
  Size size = const Size(390, 844),
  double textScale = 1,
  double keyboard = 0,
  bool dark = false,
  bool settle = true,
  double dpr = 1,
}) async {
  final s = state ?? sampleState();
  tester.view.physicalSize = size * dpr;
  tester.view.devicePixelRatio = dpr;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard * dpr);
  tester.view.padding = FakeViewPadding(top: 24 * dpr, bottom: 16 * dpr);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SizedBox()); // Không giữ trạng thái của lần bơm trước.
  await tester.pumpWidget(ChangeNotifierProvider.value(
    value: s,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, seed: s.themeSeed, compact: s.compact, effects: s.effects, companion: s.showCompanion),
      darkTheme: buildTheme(Brightness.dark, seed: s.themeSeed, compact: s.compact, effects: s.effects, companion: s.showCompanion),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    ),
  ));
  if (settle) await tester.pumpAndSettle();
  return s;
}

Finder navTab(String label) => find.descendant(of: find.byType(PillTabBar), matching: find.bySemanticsLabel(label));

/// Thêm bé mèo và Hạt nắng vào trạng thái mẫu (Góc đồng hành bật cả hai).
/// Hiệu ứng tắt để hình tĩnh (pumpAndSettle không chờ hoạt ảnh lặp).
AppState withCat(AppState s, {int growth = 84, String accessory = 'acc_scarf', bool main = true, String name = 'Mochi', bool effects = false}) {
  final n = s.now;
  s
    ..effects = effects
    ..companionMode = 'both'
    ..mainCharacter = main ? 'pet' : 'plant'
    ..companion = CompanionData(
      pet: Pet(
        id: 1,
        name: name,
        coat: 'cam',
        adoptedAt: n.subtract(const Duration(days: 12)),
        growth: growth,
        stageSeen: petStage(growth, petSpecies.first.stageGoals),
        accessory: accessory,
        plant: 'plant_monstera',
      ),
      balance: 42,
      earned: 180,
      owned: const {'acc_scarf': 1, 'acc_bow': 1, 'toy_mouse': 1, 'treat_fish': 2, 'plant_monstera': 1},
      milestones: [
        PetMilestone(1, 'adopted', n.subtract(const Duration(days: 12))),
        PetMilestone(1, 'first_item', n.subtract(const Duration(days: 9))),
        PetMilestone(1, 'stage1', n.subtract(const Duration(days: 3))),
      ],
      todaySeeds: const {RewardSource.task: 3, RewardSource.focus: 5},
      todayGrowth: 8,
    );
  return s;
}
