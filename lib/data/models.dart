import 'recurrence.dart';

export 'recurrence.dart';

/// Mức ưu tiên của một việc.
enum Priority { low, medium, high }

const priorityLabels = {
  Priority.low: 'Thấp',
  Priority.medium: 'Vừa',
  Priority.high: 'Cao',
};

/// Các lựa chọn nhắc trước hạn chót, tính bằng phút.
const remindBeforeOptions = {
  0: 'Đúng giờ hạn',
  5: 'Trước 5 phút',
  15: 'Trước 15 phút',
  30: 'Trước 30 phút',
  60: 'Trước 1 giờ',
  1440: 'Trước 1 ngày',
};

/// Một việc cần làm. Với việc lặp lại, mỗi bản ghi là một lần lặp; chỉ có một
/// lần đang mở tại một thời điểm, lần kế tiếp được tạo khi lần này xong / bỏ qua.
class Task {
  final int? id;
  final String title;
  final String description;
  final DateTime? dueAt; // Hạn chót (có thể đã được dời riêng cho lần này).
  final Priority priority;
  final RepeatRule rule;
  final DateTime? repeatAnchor; // Mốc gốc của lịch lặp (giữ ngày 31…).
  final int occurrenceIndex; // Đây là lần thứ mấy của lịch lặp (từ 0).
  final DateTime? occurrenceAt; // Thời điểm theo lịch của lần này (trước khi dời).
  final bool done;
  final bool skipped; // Đã bỏ qua lần này (không tính là hoàn thành).
  final int missedCount; // Số lần lặp trước bị lỡ và được dồn vào lần này.
  final String tag;
  final int? noteId; // Ghi chú mà việc này được tạo ra từ đó.
  final int remindBefore; // Số phút nhắc trước hạn chót.
  final DateTime? snoozedUntil; // Thông báo đã được hoãn đến lúc này.
  final int? nextId; // Lần lặp kế tiếp đã được tạo (chống tạo trùng).
  final int version; // Tăng mỗi lần ghi, để phát hiện ghi đè.
  final DateTime? completedAt;
  final DateTime createdAt;
  /// Thời lượng dự kiến (phút). 0 = việc chỉ có hạn chót; > 0 = việc chiếm
  /// một khung giờ trên lịch, kết thúc lúc [dueAt] và bắt đầu lúc [startAt].
  final int durationMin;
  final DateTime? deletedAt; // Đã chuyển vào thùng rác lúc này.
  final int? listId; // Danh sách / dự án chứa việc (null = Hộp thư chung).
  /// Các mốc nhắc thêm (số phút trước giờ bắt đầu / hạn), ngoài [remindBefore].
  /// Tối đa [maxExtraReminders] mốc, không trùng nhau và không trùng mốc chính.
  final List<int> extraReminders;
  final int? weekKey; // dayKey thứ Hai của tuần mà việc được chọn là quan trọng.
  final int? topDay; // dayKey của ngày mà việc là một trong ba việc quan trọng.
  /// Nhắc như báo thức: kênh riêng mức cao, âm báo thức, màn hình toàn phần.
  final bool alarm;
  /// Việc đang chờ việc khác: true = vẫn nhắc đúng giờ dù chưa mở khoá;
  /// false (mặc định) = chỉ nhắc khi mọi việc phải chờ đã xong.
  final bool remindWhileWaiting;

  const Task({
    this.id,
    required this.title,
    this.description = '',
    this.dueAt,
    this.priority = Priority.medium,
    this.rule = RepeatRule.none,
    this.repeatAnchor,
    this.occurrenceIndex = 0,
    this.occurrenceAt,
    this.done = false,
    this.skipped = false,
    this.missedCount = 0,
    this.tag = '',
    this.noteId,
    this.remindBefore = 0,
    this.snoozedUntil,
    this.nextId,
    this.version = 0,
    this.completedAt,
    required this.createdAt,
    this.durationMin = 0,
    this.deletedAt,
    this.listId,
    this.extraReminders = const [],
    this.weekKey,
    this.topDay,
    this.alarm = false,
    this.remindWhileWaiting = false,
  });

  /// Mọi mốc nhắc (phút trước), mốc chính đứng đầu.
  List<int> get allReminderOffsets => [remindBefore, ...extraReminders];

  /// Các mốc nhắc thêm còn ở tương lai tại [now] (không tính mốc chính).
  /// Khi đang hoãn tới S, bỏ các mốc trước S để không nhắc dồn.
  List<(int slot, DateTime at)> extraNotifyTimes(DateTime now) {
    final base = remindBase;
    if (done || base == null) return const [];
    final snooze = activeSnooze(now);
    final out = <(int, DateTime)>[];
    for (var i = 0; i < extraReminders.length && i < maxExtraReminders; i++) {
      final at = base.subtract(Duration(minutes: extraReminders[i]));
      if (!at.isAfter(now)) continue;
      if (snooze != null && !at.isAfter(snooze)) continue;
      out.add((i, at));
    }
    return out;
  }

  /// Việc chiếm một khung giờ (có giờ bắt đầu và thời lượng).
  bool get isBlock => durationMin > 0 && dueAt != null;

  /// Giờ bắt đầu: với khung giờ là [dueAt] trừ thời lượng; nếu không là null.
  DateTime? get startAt => isBlock ? dueAt!.subtract(Duration(minutes: durationMin)) : null;

  /// Mốc để nhắc: giờ bắt đầu nếu là khung giờ, nếu không là hạn chót.
  DateTime? get remindBase => startAt ?? dueAt;

  Repeat get repeat => rule.kind;
  bool get repeats => rule.repeats && dueAt != null;

  /// Mốc gốc dùng để tính lịch lặp.
  DateTime? get anchor => repeatAnchor ?? occurrenceAt ?? dueAt;

  /// Thời điểm theo lịch của lần này.
  DateTime? get slotAt => occurrenceAt ?? dueAt;

  /// Giờ nhắc theo lịch (hạn chót trừ số phút nhắc trước).
  DateTime? get remindAt => remindBase?.subtract(Duration(minutes: remindBefore));

  /// Lần hoãn còn hiệu lực tại [now], nếu có.
  DateTime? activeSnooze(DateTime now) {
    final s = snoozedUntil;
    return (!done && s != null && s.isAfter(now)) ? s : null;
  }

  /// Thời điểm sẽ gửi thông báo: lần hoãn nếu có, nếu không là giờ nhắc.
  /// Trả về null nếu việc đã xong, không có giờ, hoặc giờ đã qua.
  DateTime? notifyAt(DateTime now) {
    if (done) return null;
    final snooze = activeSnooze(now);
    if (snooze != null) return snooze;
    final r = remindAt;
    return (r != null && r.isAfter(now)) ? r : null;
  }

  /// Có hạn chót nhưng giờ nhắc đã qua và không có lần hoãn nào.
  bool reminderMissed(DateTime now) => !done && remindAt != null && notifyAt(now) == null;

  bool overdueAt(DateTime now) => !done && dueAt != null && dueAt!.isBefore(now);
  bool get isOverdue => overdueAt(DateTime.now());
  bool get isToday => dueAt != null && isSameDay(dueAt!, DateTime.now());

  /// Lần lặp kế tiếp sau lần này, tính từ [now]: luôn ở tương lai, theo lịch gốc,
  /// tôn trọng ngày kết thúc / số lần. Null nếu không lặp hoặc lịch đã hết.
  Slot? nextSlot({required DateTime now}) {
    final a = anchor;
    final slot = slotAt;
    if (!repeats || a == null || slot == null) return null;
    final threshold = slot.isAfter(now) ? slot : now;
    return slotAfter(a, rule, threshold);
  }

  /// Hạn của lần lặp kế tiếp (giữ cho mã cũ và kiểm thử).
  DateTime? nextDue({required DateTime now}) => nextSlot(now: now)?.at;

  /// Lần lặp theo lịch ngay sau lần này (không xét [now]) — dùng để đặt
  /// "lời nhắc định kỳ kế tiếp" khi lần này chưa xong.
  Slot? followingSlot() {
    final a = anchor;
    final slot = slotAt;
    if (!repeats || a == null || slot == null) return null;
    return slotAfter(a, rule, slot);
  }

  Task copyWith({
    int? id,
    String? title,
    String? description,
    DateTime? dueAt,
    bool clearDue = false,
    Priority? priority,
    RepeatRule? rule,
    DateTime? repeatAnchor,
    bool clearAnchor = false,
    int? occurrenceIndex,
    DateTime? occurrenceAt,
    bool clearOccurrenceAt = false,
    bool? done,
    bool? skipped,
    int? missedCount,
    String? tag,
    int? noteId,
    int? remindBefore,
    DateTime? snoozedUntil,
    bool clearSnooze = false,
    int? nextId,
    bool clearNextId = false,
    int? version,
    DateTime? completedAt,
    bool clearCompleted = false,
    DateTime? createdAt,
    int? durationMin,
    DateTime? deletedAt,
    bool clearNote = false,
    bool clearDeleted = false,
    int? listId,
    bool clearList = false,
    List<int>? extraReminders,
    int? weekKey,
    bool clearWeek = false,
    int? topDay,
    bool clearTop = false,
    bool? alarm,
    bool? remindWhileWaiting,
  }) {
    return Task(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      dueAt: clearDue ? null : (dueAt ?? this.dueAt),
      priority: priority ?? this.priority,
      rule: rule ?? this.rule,
      repeatAnchor: clearAnchor ? null : (repeatAnchor ?? this.repeatAnchor),
      occurrenceIndex: occurrenceIndex ?? this.occurrenceIndex,
      occurrenceAt: clearOccurrenceAt ? null : (occurrenceAt ?? this.occurrenceAt),
      done: done ?? this.done,
      skipped: skipped ?? this.skipped,
      missedCount: missedCount ?? this.missedCount,
      tag: tag ?? this.tag,
      remindBefore: remindBefore ?? this.remindBefore,
      snoozedUntil: clearSnooze ? null : (snoozedUntil ?? this.snoozedUntil),
      nextId: clearNextId ? null : (nextId ?? this.nextId),
      version: version ?? this.version,
      completedAt: clearCompleted ? null : (completedAt ?? this.completedAt),
      createdAt: createdAt ?? this.createdAt,
      durationMin: durationMin ?? this.durationMin,
      deletedAt: clearDeleted ? null : (deletedAt ?? this.deletedAt),
      noteId: clearNote ? null : (noteId ?? this.noteId),
      listId: clearList ? null : (listId ?? this.listId),
      extraReminders: extraReminders ?? this.extraReminders,
      weekKey: clearWeek ? null : (weekKey ?? this.weekKey),
      topDay: clearTop ? null : (topDay ?? this.topDay),
      alarm: alarm ?? this.alarm,
      remindWhileWaiting: remindWhileWaiting ?? this.remindWhileWaiting,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'description': description,
        'duration_min': durationMin,
        'deleted_at': deletedAt?.millisecondsSinceEpoch,
        'due_at': dueAt?.millisecondsSinceEpoch,
        'priority': priority.index,
        'repeat_rule': rule.kind.index,
        'repeat_interval': rule.interval,
        'repeat_weekdays': rule.weekdays,
        'repeat_until': rule.until?.millisecondsSinceEpoch,
        'repeat_count': rule.count,
        'repeat_anchor': repeatAnchor?.millisecondsSinceEpoch,
        'occurrence_index': occurrenceIndex,
        'occurrence_at': occurrenceAt?.millisecondsSinceEpoch,
        'done': done ? 1 : 0,
        'skipped': skipped ? 1 : 0,
        'missed_count': missedCount,
        'tag': tag,
        'note_id': noteId,
        'remind_before': remindBefore,
        'snoozed_until': snoozedUntil?.millisecondsSinceEpoch,
        'next_id': nextId,
        'version': version,
        'completed_at': completedAt?.millisecondsSinceEpoch,
        'created_at': createdAt.millisecondsSinceEpoch,
        'list_id': listId,
        'reminders': extraReminders.join(','),
        'week_key': weekKey,
        'top_day': topDay,
        'alarm': alarm ? 1 : 0,
        'dep_remind': remindWhileWaiting ? 1 : 0,
      };

  factory Task.fromMap(Map<String, Object?> m) => Task(
        id: m['id'] as int?,
        title: m['title'] as String,
        description: (m['description'] as String?) ?? '',
        dueAt: _date(m['due_at']),
        priority: Priority.values[(m['priority'] as int?) ?? 1],
        rule: RepeatRule(
          kind: Repeat.values[(m['repeat_rule'] as int?) ?? 0],
          interval: (m['repeat_interval'] as int?) ?? 1,
          weekdays: (m['repeat_weekdays'] as int?) ?? 0,
          until: _date(m['repeat_until']),
          count: m['repeat_count'] as int?,
        ),
        repeatAnchor: _date(m['repeat_anchor']),
        occurrenceIndex: (m['occurrence_index'] as int?) ?? 0,
        occurrenceAt: _date(m['occurrence_at']),
        done: (m['done'] as int?) == 1,
        skipped: (m['skipped'] as int?) == 1,
        missedCount: (m['missed_count'] as int?) ?? 0,
        tag: (m['tag'] as String?) ?? '',
        noteId: m['note_id'] as int?,
        remindBefore: (m['remind_before'] as int?) ?? 0,
        snoozedUntil: _date(m['snoozed_until']),
        nextId: m['next_id'] as int?,
        version: (m['version'] as int?) ?? 0,
        completedAt: _date(m['completed_at']),
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
        durationMin: (m['duration_min'] as int?) ?? 0,
        deletedAt: _date(m['deleted_at']),
        listId: m['list_id'] as int?,
        extraReminders: parseReminderList(m['reminders'] as String?, primary: (m['remind_before'] as int?) ?? 0),
        weekKey: m['week_key'] as int?,
        topDay: m['top_day'] as int?,
        alarm: (m['alarm'] as int?) == 1,
        remindWhileWaiting: (m['dep_remind'] as int?) == 1,
      );
}

/// Số mốc nhắc thêm tối đa cho một việc (tổng cộng 4 mốc kể cả mốc chính).
const maxExtraReminders = 3;

/// Đọc danh sách mốc nhắc thêm: bỏ giá trị lỗi, âm, trùng nhau hoặc trùng
/// mốc chính; sắp xếp từ xa đến gần; giữ tối đa [maxExtraReminders] mốc.
List<int> parseReminderList(String? raw, {required int primary}) {
  if (raw == null || raw.trim().isEmpty) return const [];
  return normalizeReminders([for (final p in raw.split(',')) int.tryParse(p.trim()) ?? -1], primary: primary);
}

List<int> normalizeReminders(Iterable<int> values, {required int primary}) {
  final set = <int>{};
  for (final v in values) {
    if (v < 0 || v > 60 * 24 * 14 || v == primary) continue;
    set.add(v);
  }
  final list = set.toList()..sort((a, b) => b.compareTo(a));
  return list.take(maxExtraReminders).toList();
}

DateTime? _date(Object? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms as int);

bool isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// Một ghi chú văn bản.
class Note {
  final int? id;
  final String title;
  final String content;
  final String tag;
  final bool pinned;
  final DateTime updatedAt;
  final int color; // Chỉ số trong bảng màu ghi chú (0 = mặc định).
  final String notebook; // Sổ / chủ đề ('' = chưa xếp sổ).
  /// Ghi chú bí mật: tiêu đề và nội dung chỉ nằm trong [cipher] (đã mã hoá);
  /// [title] và [content] để trống trong cơ sở dữ liệu.
  final bool secret;
  final String cipher;

  const Note({
    this.id,
    required this.title,
    this.content = '',
    this.tag = '',
    this.pinned = false,
    required this.updatedAt,
    this.color = 0,
    this.notebook = '',
    this.secret = false,
    this.cipher = '',
  });

  Note copyWith({
    int? id,
    String? title,
    String? content,
    String? tag,
    bool? pinned,
    DateTime? updatedAt,
    int? color,
    String? notebook,
    bool? secret,
    String? cipher,
  }) {
    return Note(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      tag: tag ?? this.tag,
      pinned: pinned ?? this.pinned,
      updatedAt: updatedAt ?? this.updatedAt,
      color: color ?? this.color,
      notebook: notebook ?? this.notebook,
      secret: secret ?? this.secret,
      cipher: cipher ?? this.cipher,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'content': content,
        'tag': tag,
        'pinned': pinned ? 1 : 0,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'color': color,
        'notebook': notebook,
        'secret': secret ? 1 : 0,
        'cipher': cipher,
      };

  factory Note.fromMap(Map<String, Object?> m) => Note(
        id: m['id'] as int?,
        title: m['title'] as String,
        content: (m['content'] as String?) ?? '',
        tag: (m['tag'] as String?) ?? '',
        pinned: (m['pinned'] as int) == 1,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updated_at'] as int),
        color: (m['color'] as int?) ?? 0,
        notebook: (m['notebook'] as String?) ?? '',
        secret: (m['secret'] as int?) == 1,
        cipher: (m['cipher'] as String?) ?? '',
      );
}

/// Một việc con trong checklist của một việc.
class Subtask {
  final int? id;
  final int? taskId;
  final String title;
  final bool done;
  final int position;

  const Subtask({
    this.id,
    this.taskId,
    required this.title,
    this.done = false,
    this.position = 0,
  });

  Subtask copyWith({int? id, int? taskId, String? title, bool? done, int? position}) =>
      Subtask(
        id: id ?? this.id,
        taskId: taskId ?? this.taskId,
        title: title ?? this.title,
        done: done ?? this.done,
        position: position ?? this.position,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'task_id': taskId,
        'title': title,
        'done': done ? 1 : 0,
        'position': position,
      };

  factory Subtask.fromMap(Map<String, Object?> m) => Subtask(
        id: m['id'] as int?,
        taskId: m['task_id'] as int?,
        title: m['title'] as String,
        done: (m['done'] as int) == 1,
        position: (m['position'] as int?) ?? 0,
      );
}

/// Một nhãn có màu, dùng chung cho việc và ghi chú.
class TagInfo {
  final int? id;
  final String name;
  final int color; // Giá trị ARGB.

  const TagInfo({this.id, required this.name, required this.color});

  Map<String, Object?> toMap() => {'id': id, 'name': name, 'color': color};

  factory TagInfo.fromMap(Map<String, Object?> m) => TagInfo(
        id: m['id'] as int?,
        name: m['name'] as String,
        color: m['color'] as int,
      );
}

/// Bảng màu cho nhãn.
const tagPalette = <int>[
  0xFF2457C5, // xanh dương
  0xFF2F7D4F, // xanh lá
  0xFFD9480F, // cam
  0xFF9C36B5, // tím
  0xFFC2255C, // hồng
  0xFF0B7285, // xanh ngọc
  0xFF5F3DC4, // chàm
  0xFF795548, // nâu
];

/// Các mốc nhắc gợi ý khi thêm nhiều mốc (phút trước giờ bắt đầu / hạn).
const reminderOffsetChoices = [0, 5, 10, 15, 30, 60, 120, 1440, 2880];

/// "30 phút", "1 giờ", "1 ngày"… (0 = "đúng giờ").
String reminderOffsetLabel(int minutes) {
  if (minutes == 0) return 'đúng giờ';
  if (minutes % 1440 == 0) return '${minutes ~/ 1440} ngày';
  if (minutes % 60 == 0) return '${minutes ~/ 60} giờ';
  if (minutes > 60) return '${minutes ~/ 60} giờ ${minutes % 60} phút';
  return '$minutes phút';
}
