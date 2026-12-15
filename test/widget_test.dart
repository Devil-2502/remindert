import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/screens/stats_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('Màn hình thống kê tuần: số việc xong và câu mô tả biểu đồ', (tester) async {
    final now = DateTime.now();
    final state = AppState()
      ..loading = false
      ..tasks = [
        Task(title: 'Ôn tập AI', dueAt: now.add(const Duration(days: 1)), createdAt: now),
        Task(title: 'Nộp báo cáo', done: true, completedAt: now, createdAt: now),
        Task(title: 'Đọc sách', done: true, completedAt: now, createdAt: now),
      ];
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: state,
      child: const MaterialApp(home: StatsScreen()),
    ));
    expect(find.text('Thống kê'), findsOneWidget);
    expect(find.text('việc xong'), findsOneWidget);
    expect(find.text('2'), findsWidgets); // 2 việc xong tuần này
    expect(find.text('Xem tổng kết dạng story'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('2 việc xong trong tuần này'), 200);
    expect(find.textContaining('2 việc xong trong tuần này'), findsOneWidget);
  });
}
