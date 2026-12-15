import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/screens/format.dart';
import 'package:app_remind/screens/task_editor.dart' show quickTimes;
import 'package:flutter_test/flutter_test.dart';

void main() {
  final created = DateTime(2026, 12, 1);

  test('Việc lặp hằng tuần có hạn kế tiếp sau 7 ngày', () {
    final t = Task(title: 'Họp nhóm', dueAt: DateTime(2026, 12, 11, 14), rule: const RepeatRule(kind: Repeat.weekly), createdAt: created);
    expect(t.nextDue(now: DateTime(2026, 12, 11, 15)), DateTime(2026, 12, 18, 14));
  });

  test('Việc lặp hằng tháng giữ nguyên ngày và giờ', () {
    final t = Task(title: 'Đóng tiền điện', dueAt: DateTime(2026, 12, 15, 9), rule: const RepeatRule(kind: Repeat.monthly), createdAt: created);
    expect(t.nextDue(now: DateTime(2026, 12, 15, 10)), DateTime(2027, 1, 15, 9));
  });

  test('Việc không lặp thì không có hạn kế tiếp', () {
    final t = Task(title: 'Nộp báo cáo', dueAt: DateTime(2026, 12, 15), createdAt: created);
    expect(t.nextDue(now: DateTime(2026, 12, 15)), isNull);
  });

  test('Việc chưa xong và đã qua hạn là quá hạn', () {
    final past = DateTime.now().subtract(const Duration(hours: 1));
    expect(Task(title: 'a', dueAt: past, createdAt: created).isOverdue, isTrue);
    expect(Task(title: 'a', dueAt: past, done: true, createdAt: created).isOverdue, isFalse);
  });

  test('Lưu rồi đọc lại từ map giữ nguyên dữ liệu', () {
    final t = Task(id: 3, title: 'x', dueAt: DateTime(2026, 12, 9, 8), priority: Priority.high, tag: 'Học tập', createdAt: created);
    final back = Task.fromMap(t.toMap());
    expect(back.title, 'x');
    expect(back.dueAt, t.dueAt);
    expect(back.priority, Priority.high);
    expect(back.tag, 'Học tập');
  });

  test('Định dạng giờ nhắc', () {
    final now = DateTime.now();
    expect(formatDue(DateTime(now.year, now.month, now.day, 20, 0)), 'Hôm nay, 20:00');
    expect(formatDue(null), 'Chưa đặt giờ');
  });

  test('Nhắc trước 15 phút thì giờ thông báo sớm hơn hạn chót 15 phút', () {
    final t = Task(title: 'a', dueAt: DateTime(2026, 12, 9, 8), remindBefore: 15, createdAt: created);
    expect(t.remindAt, DateTime(2026, 12, 9, 7, 45));
  });

  test('Giờ chọn nhanh: 10 phút nữa, 1 giờ nữa, tối nay (nếu còn sớm), ngày mai, thứ Hai tới', () {
    final morning = quickTimes(DateTime(2026, 12, 8, 9, 0, 30)); // Thứ Ba
    expect(morning.map((e) => e.$1),
        ['10 phút nữa', '1 giờ nữa', 'Tối nay 20:00', 'Ngày mai 08:00', 'Thứ Hai tới 08:00']);
    expect(morning[0].$2, DateTime(2026, 12, 8, 9, 11)); // Làm tròn lên phút.
    expect(morning[1].$2, DateTime(2026, 12, 8, 10, 1));
    expect(morning.last.$2, DateTime(2026, 12, 14, 8));
    expect(quickTimes(DateTime(2026, 12, 8, 21)).map((e) => e.$1), isNot(contains('Tối nay 20:00')));
  });

  test('Thống kê: chuỗi ngày và số việc xong trong tuần', () {
    final now = DateTime(2026, 12, 10, 12); // Thứ Năm
    Task done(DateTime at) => Task(title: 'x', done: true, completedAt: at, createdAt: created);
    final stats = Stats.from([
      done(DateTime(2026, 12, 10, 9)),
      done(DateTime(2026, 12, 9, 9)),
      done(DateTime(2026, 12, 9, 10)),
      done(DateTime(2026, 12, 8, 9)),
      done(DateTime(2026, 12, 6, 9)), // Chủ nhật tuần trước, đứt chuỗi
      Task(title: 'chưa xong', createdAt: created),
    ], now);
    expect(stats.streak, 3);
    expect(stats.doneThisWeek, 4);
    expect(stats.pending, 1);
    expect(stats.last7Days, [0, 0, 1, 0, 1, 2, 1]);
  });

  test('Việc con đọc lại từ map giữ nguyên dữ liệu', () {
    const s = Subtask(id: 1, taskId: 2, title: 'Viết mở bài', done: true, position: 3);
    final back = Subtask.fromMap(s.toMap());
    expect(back.title, 'Viết mở bài');
    expect(back.done, isTrue);
    expect(back.position, 3);
  });
}
