import 'package:app_remind/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final created = DateTime(2026, 1, 1);

  group('Lặp hằng tháng khi ngày không tồn tại', () {
    test('31/01 → 28/02 → 31/03 → 30/04 (giữ ngày gốc 31)', () {
      final anchor = DateTime(2026, 1, 31, 9);
      expect(occurrenceOf(anchor, Repeat.monthly, 1), DateTime(2026, 2, 28, 9));
      expect(occurrenceOf(anchor, Repeat.monthly, 2), DateTime(2026, 3, 31, 9));
      expect(occurrenceOf(anchor, Repeat.monthly, 3), DateTime(2026, 4, 30, 9));
      expect(occurrenceOf(anchor, Repeat.monthly, 4), DateTime(2026, 5, 31, 9));
    });

    test('Năm nhuận: 31/01/2028 → 29/02/2028', () {
      expect(addMonthsClamped(DateTime(2028, 1, 31, 7), 1), DateTime(2028, 2, 29, 7));
    });

    test('Qua năm: 31/12 → 31/01 năm sau', () {
      expect(addMonthsClamped(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 31));
      expect(addMonthsClamped(DateTime(2026, 11, 30), 3), DateTime(2027, 2, 28));
    });

    test('Hoàn thành lần 28/02 thì lần kế tiếp là 31/03, không phải 28/03', () {
      final feb = Task(
        title: 'Đóng tiền nhà',
        dueAt: DateTime(2026, 2, 28, 9),
        rule: const RepeatRule(kind: Repeat.monthly),
        repeatAnchor: DateTime(2026, 1, 31, 9),
        createdAt: created,
      );
      expect(feb.nextDue(now: DateTime(2026, 2, 28, 10)), DateTime(2026, 3, 31, 9));
    });
  });

  group('Việc lặp quá hạn nhiều chu kỳ', () {
    test('Hằng ngày, quá hạn 10 ngày: lần kế tiếp rơi vào ngày mai theo giờ gốc', () {
      final t = Task(title: 'Uống thuốc', dueAt: DateTime(2026, 3, 1, 8), rule: const RepeatRule(kind: Repeat.daily), createdAt: created);
      final next = t.nextDue(now: DateTime(2026, 3, 11, 12));
      expect(next, DateTime(2026, 3, 12, 8));
    });

    test('Hằng ngày, hoàn thành trước giờ hẹn hôm nay: lần kế tiếp là ngày mai', () {
      final t = Task(title: 'Uống thuốc', dueAt: DateTime(2026, 3, 11, 20), rule: const RepeatRule(kind: Repeat.daily), createdAt: created);
      expect(t.nextDue(now: DateTime(2026, 3, 11, 12)), DateTime(2026, 3, 12, 20));
    });

    test('Hằng tuần, quá hạn 5 tuần: giữ đúng thứ trong tuần và ở tương lai', () {
      final t = Task(title: 'Họp nhóm', dueAt: DateTime(2026, 1, 2, 14), rule: const RepeatRule(kind: Repeat.weekly), createdAt: created); // Thứ Sáu
      final now = DateTime(2026, 2, 9, 9);
      final next = t.nextDue(now: now)!;
      expect(next.isAfter(now), isTrue);
      expect(next.weekday, DateTime.friday);
      expect(next, DateTime(2026, 2, 13, 14));
    });

    test('Hằng tháng ngày 31, quá hạn nhiều tháng: theo lịch gốc ở tương lai', () {
      final t = Task(
        title: 'Báo cáo tháng',
        dueAt: DateTime(2026, 1, 31, 17),
        rule: const RepeatRule(kind: Repeat.monthly),
        createdAt: created,
      );
      expect(t.nextDue(now: DateTime(2026, 4, 2, 8)), DateTime(2026, 4, 30, 17));
      expect(t.nextDue(now: DateTime(2026, 5, 1, 8)), DateTime(2026, 5, 31, 17));
    });

    test('Lịch chạy nhiều năm vẫn tính nhanh và luôn ở tương lai', () {
      final t = Task(title: 'x', dueAt: DateTime(2020, 1, 1, 6), rule: const RepeatRule(kind: Repeat.daily), createdAt: created);
      final now = DateTime(2026, 6, 15, 7);
      expect(t.nextDue(now: now), DateTime(2026, 6, 16, 6));
    });
  });

  group('Hoãn thông báo', () {
    final now = DateTime(2026, 5, 1, 8, 0);

    test('Đang hoãn thì thông báo theo giờ hoãn, không theo giờ nhắc', () {
      final t = Task(
        title: 'x',
        dueAt: DateTime(2026, 5, 1, 7, 55),
        snoozedUntil: DateTime(2026, 5, 1, 8, 5),
        createdAt: created,
      );
      expect(t.activeSnooze(now), DateTime(2026, 5, 1, 8, 5));
      expect(t.notifyAt(now), DateTime(2026, 5, 1, 8, 5));
      expect(t.reminderMissed(now), isFalse);
    });

    test('Hết giờ hoãn thì không còn hiện "Đã hoãn"', () {
      final t = Task(title: 'x', dueAt: DateTime(2026, 5, 1, 9), snoozedUntil: DateTime(2026, 5, 1, 7), createdAt: created);
      expect(t.activeSnooze(now), isNull);
      expect(t.notifyAt(now), DateTime(2026, 5, 1, 9));
    });

    test('Việc đã xong thì không hoãn, không nhắc', () {
      final t = Task(title: 'x', dueAt: DateTime(2026, 5, 1, 9), snoozedUntil: DateTime(2026, 5, 1, 9), done: true, createdAt: created);
      expect(t.activeSnooze(now), isNull);
      expect(t.notifyAt(now), isNull);
    });

    test('Giờ nhắc trước hạn đã qua thì được đánh dấu là lỡ giờ nhắc', () {
      final t = Task(title: 'x', dueAt: DateTime(2026, 5, 1, 8, 10), remindBefore: 30, createdAt: created);
      expect(t.remindAt, DateTime(2026, 5, 1, 7, 40));
      expect(t.notifyAt(now), isNull);
      expect(t.reminderMissed(now), isTrue);
    });

    test('Thời điểm hoãn được giữ nguyên khi lưu rồi đọc lại', () {
      final t = Task(id: 4, title: 'x', snoozedUntil: DateTime(2026, 5, 1, 8, 10), createdAt: created);
      expect(Task.fromMap(t.toMap()).snoozedUntil, DateTime(2026, 5, 1, 8, 10));
    });
  });
}
