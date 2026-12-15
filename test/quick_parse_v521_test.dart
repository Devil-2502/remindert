import 'package:app_remind/data/quick_parse.dart';
import 'package:app_remind/data/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 9, 21, 30); // Thứ Tư, 21:30.

  group('5.2.1 sửa lỗi mất chữ', () {
    test('"mỗi ngày" không còn sót chữ "mỗi" trong tên', () {
      final r = parseQuickAdd('uống thuốc 8 giờ sáng mỗi ngày', now);
      expect(r.title, 'uống thuốc');
      expect(r.due, DateTime(2026, 12, 10, 8));
      expect(r.rule.kind, Repeat.daily);
    });
    test('"thứ 3, 5" không còn để lại ", 5"', () {
      final r = parseQuickAdd('gym 6h sáng thứ 3, 5', now);
      expect(r.title, 'gym');
      expect(r.rule.kind, Repeat.weekly);
      expect(r.rule.weekdays, weekdayBit(DateTime.tuesday) | weekdayBit(DateTime.thursday));
      expect(r.due, DateTime(2026, 12, 10, 6)); // Thứ Năm gần nhất.
    });
    test('tên kết thúc bằng chữ "ngày" vẫn giữ nguyên', () {
      expect(parseQuickAdd('viết nhật ký mỗi ngày', now).title, 'viết nhật ký');
      expect(parseQuickAdd('kỷ niệm ngày cưới mai 8h', now).title, 'kỷ niệm ngày cưới');
    });
  });

  group('5.2.1 hiểu thêm cách nói', () {
    test('lặp lại', () {
      expect(parseQuickAdd('tưới cây hằng tuần', now).rule.kind, Repeat.weekly);
      final every2 = parseQuickAdd('uống nước mỗi 2 ngày', now).rule;
      expect(every2.kind, Repeat.daily);
      expect(every2.interval, 2);
      final yoga = parseQuickAdd('tập yoga thứ 2, 4, 6 6h sáng', now);
      expect(yoga.title, 'tập yoga');
      expect(yoga.rule.weekdays,
          weekdayBit(DateTime.monday) | weekdayBit(DateTime.wednesday) | weekdayBit(DateTime.friday));
      expect(yoga.due, DateTime(2026, 12, 11, 6));
      final run = parseQuickAdd('chạy bộ ngày thường 5h30 sáng', now);
      expect(run.rule.weekdays, workdaysMask);
      expect(run.due, DateTime(2026, 12, 10, 5, 30));
      expect(parseQuickAdd('ăn sáng mỗi sáng 7h', now).rule.kind, Repeat.daily);
    });
    test('sau X phút / nửa tiếng nữa', () {
      expect(parseQuickAdd('gọi lại sau 30 phút', now).due, DateTime(2026, 12, 9, 22, 0));
      expect(parseQuickAdd('gọi điện nửa tiếng nữa', now).due, DateTime(2026, 12, 9, 22, 0));
      final r = parseQuickAdd('sau 2 tiếng gọi lại', now);
      expect(r.title, 'gọi lại');
      expect(r.due, DateTime(2026, 12, 9, 23, 30));
    });
    test('tuần sau, cuối tuần, cuối tháng, đầu tháng sau, ngày 15', () {
      expect(parseQuickAdd('họp nhóm tuần sau', now).due, DateTime(2026, 12, 14, 9));
      expect(parseQuickAdd('mua quà cuối tuần', now).due, DateTime(2026, 12, 12, 9));
      expect(parseQuickAdd('nộp báo cáo cuối tháng', now).due, DateTime(2026, 12, 31, 9));
      expect(parseQuickAdd('nộp thuế đầu tháng sau', now).due, DateTime(2027, 1, 1, 9));
      final r = parseQuickAdd('trả tiền nhà ngày 15', now);
      expect(r.title, 'trả tiền nhà');
      expect(r.due, DateTime(2026, 12, 15, 9));
      // Ngày 5 đã qua trong tháng này: sang tháng sau.
      expect(parseQuickAdd('đóng tiền điện ngày 5', now).due, DateTime(2027, 1, 5, 9));
    });
    test('thời lượng', () {
      final r = parseQuickAdd('đọc sách 9h tối trong 30 phút', now);
      expect(r.title, 'đọc sách');
      expect(r.durationMin, 30);
      expect(r.due, DateTime(2026, 12, 10, 21));
      expect(parseQuickAdd('nghỉ ngơi trong 2 tiếng', now).durationMin, 120);
    });
    test('ưu tiên cao: "!!" hoặc "gấp"', () {
      final r = parseQuickAdd('gửi mail sếp !!', now);
      expect(r.title, 'gửi mail sếp');
      expect(r.high, isTrue);
      expect(r.understood, isTrue);
      expect(parseQuickAdd('xem phim gấp', now).high, isTrue);
      expect(parseQuickAdd('đi chợ', now).understood, isFalse);
    });
  });

  group('5.2.1 không gợi ý giờ đã qua', () {
    test('giờ đã qua, không nói ngày: tự sang ngày mai', () {
      final r = parseQuickAdd('gọi mẹ 8h tối', now);
      expect(r.due, DateTime(2026, 12, 10, 20));
      expect(r.past, isFalse);
    });
    test('nói rõ "chiều nay" khi đã tối: giữ nhưng đánh dấu đã qua', () {
      final r = parseQuickAdd('đi chợ chiều nay', now);
      expect(r.past, isTrue);
    });
  });
}
