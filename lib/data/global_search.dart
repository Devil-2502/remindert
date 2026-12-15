import 'models.dart';
import 'planner_extra.dart';
import 'planner_models.dart';
import 'vi_text.dart';

/// Loại kết quả trong tìm kiếm toàn app.
enum SearchKind { task, note, habit, list }

/// Khoảng thời gian lọc (theo hạn của việc / lần sửa ghi chú).
enum SearchRange { all, today, week, month }

/// Trạng thái lọc cho việc.
enum SearchStatus { any, open, done }

class SearchFilter {
  final Set<SearchKind> kinds; // Rỗng = tất cả.
  final String tag; // '' = mọi nhãn.
  final SearchRange range;
  final SearchStatus status;

  const SearchFilter({this.kinds = const {}, this.tag = '', this.range = SearchRange.all, this.status = SearchStatus.any});

  bool allows(SearchKind k) => kinds.isEmpty || kinds.contains(k);

  bool get isDefault => kinds.isEmpty && tag.isEmpty && range == SearchRange.all && status == SearchStatus.any;
}

class SearchResults {
  final List<Task> tasks;
  final List<Note> notes;
  final List<Habit> habits;
  final List<TaskList> lists;
  const SearchResults({this.tasks = const [], this.notes = const [], this.habits = const [], this.lists = const []});

  int get total => tasks.length + notes.length + habits.length + lists.length;
}

/// Ngày có nằm trong khoảng [range] tính từ [now] không (cả quá khứ lẫn sắp tới).
bool inRange(DateTime? d, SearchRange range, DateTime now) {
  if (range == SearchRange.all) return true;
  if (d == null) return false;
  final start = DateTime(now.year, now.month, now.day);
  final days = switch (range) { SearchRange.today => 1, SearchRange.week => 7, SearchRange.month => 30, SearchRange.all => 0 };
  // Lấy cửa sổ đối xứng: N ngày trước đến N ngày sau (hôm nay = chỉ hôm nay).
  final from = range == SearchRange.today ? start : start.subtract(Duration(days: days - 1));
  final to = start.add(Duration(days: days));
  return !d.isBefore(from) && d.isBefore(to);
}

/// Tìm trên việc, ghi chú, thói quen, danh sách. Không phân biệt dấu.
/// Ghi chú bí mật không bao giờ xuất hiện. Việc trong thùng rác bị loại.
SearchResults globalSearch({
  required String query,
  required SearchFilter filter,
  required DateTime now,
  required List<Task> tasks,
  required List<Note> notes,
  required List<Habit> habits,
  required List<TaskList> lists,
  List<String> Function(Task t)? subtaskTitles,
}) {
  final q = query.trim();
  if (q.isEmpty && filter.isDefault) return const SearchResults();
  bool tagOk(String tag) => filter.tag.isEmpty || tag == filter.tag;

  final ts = !filter.allows(SearchKind.task)
      ? <Task>[]
      : tasks.where((t) {
          if (t.deletedAt != null) return false;
          if (filter.status == SearchStatus.open && t.done) return false;
          if (filter.status == SearchStatus.done && !t.done) return false;
          if (!tagOk(t.tag)) return false;
          if (!inRange(t.dueAt ?? t.completedAt, filter.range, now)) return false;
          return q.isEmpty || matchesQuery(q, [t.title, t.description, t.tag, ...?subtaskTitles?.call(t)]);
        }).toList()
    ..sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      final ad = a.dueAt, bd = b.dueAt;
      if (ad == null || bd == null) return ad == null ? (bd == null ? 0 : 1) : -1;
      return ad.compareTo(bd);
    });

  // Ghi chú không có trạng thái xong; lọc "Đã xong" thì bỏ ghi chú.
  final ns = !filter.allows(SearchKind.note) || filter.status == SearchStatus.done
      ? <Note>[]
      : notes.where((n) {
          if (n.secret) return false;
          if (!tagOk(n.tag)) return false;
          if (!inRange(n.updatedAt, filter.range, now)) return false;
          return q.isEmpty || matchesQuery(q, [n.title, n.content, n.tag, n.notebook]);
        }).toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  // Thói quen và danh sách không có nhãn/ngày: chỉ hiện khi không lọc nhãn/ngày.
  final plain = filter.tag.isEmpty && filter.range == SearchRange.all && filter.status == SearchStatus.any;
  final hs = !filter.allows(SearchKind.habit) || !plain || q.isEmpty
      ? <Habit>[]
      : habits.where((h) => matchesQuery(q, [h.name])).toList();
  final ls = !filter.allows(SearchKind.list) || !plain || q.isEmpty
      ? <TaskList>[]
      : lists.where((l) => matchesQuery(q, [l.name, l.description])).toList();
  return SearchResults(tasks: ts, notes: ns, habits: hs, lists: ls);
}
