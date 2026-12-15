import 'models.dart';
import 'planner_models.dart';

/// 5.1: dữ liệu mẫu (tuỳ chọn ở bước cuối hướng dẫn đầu). Giúp nhìn thấy app
/// "có sức sống" ngay; xoá được bằng một chạm (chỉ xoá đúng những mục mẫu).
List<Task> sampleTasks(DateTime now) {
  final d = DateTime(now.year, now.month, now.day);
  DateTime at(int h, int m, [int day = 0]) => DateTime(d.year, d.month, d.day + day, h, m);
  final later = now.hour < 20;
  return [
    Task(title: 'Uống một cốc nước', dueAt: later ? at(now.hour + 1, 0) : at(8, 0, 1), priority: Priority.low, createdAt: now, tag: ''),
    Task(title: 'Xem lại kế hoạch tuần', dueAt: at(20, 30, later ? 0 : 1), durationMin: 20, createdAt: now),
    Task(title: 'Gọi điện cho bố mẹ', dueAt: at(19, 0, 1), priority: Priority.high, createdAt: now),
    Task(title: 'Đi chợ: rau, trứng, sữa', dueAt: at(17, 30, 2), createdAt: now),
    Task(title: 'Đọc 10 trang sách', createdAt: now, durationMin: 15),
  ];
}

List<Note> sampleNotes(DateTime now) => [
  Note(
    title: 'Chào mừng đến với ReminderT',
    content:
        '# Mẹo nhanh\n- [ ] Vuốt phải một việc để đánh dấu xong\n- [ ] Vuốt trái để hoãn\n- [ ] Nhấn giữ nút + để thêm ghi chú hoặc đếm ngược\n'
        'Đây là ghi chú mẫu, xoá được trong Cài đặt > Dữ liệu.',
    color: 1,
    pinned: true,
    updatedAt: now,
  ),
  Note(title: 'Ý tưởng cuối tuần', content: '- Đi dạo công viên\n- Nấu món mới\n- Gọi cho bạn cũ', color: 2, updatedAt: now),
];

Habit sampleHabit(DateTime now) =>
    Habit(name: 'Đi bộ 15 phút', icon: 'walk', color: 0xFF3F9A4A, kind: HabitKind.minutes, target: 15, createdAt: now);

/// Mã các mục mẫu, lưu ở cài đặt `sample_data` dạng "t:1,2;n:3;h:4".
class SampleIds {
  final List<int> tasks, notes, habits;
  const SampleIds(this.tasks, this.notes, this.habits);
  static const empty = SampleIds([], [], []);
  bool get isEmpty => tasks.isEmpty && notes.isEmpty && habits.isEmpty;

  String encode() => 't:${tasks.join(',')};n:${notes.join(',')};h:${habits.join(',')}';

  static SampleIds parse(String? raw) {
    if (raw == null || raw.isEmpty) return empty;
    List<int> part(String key) {
      for (final p in raw.split(';')) {
        if (p.startsWith('$key:')) {
          return [for (final x in p.substring(2).split(',')) ?int.tryParse(x)];
        }
      }
      return const [];
    }

    return SampleIds(part('t'), part('n'), part('h'));
  }
}
