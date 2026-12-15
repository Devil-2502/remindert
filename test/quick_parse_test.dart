import 'package:app_remind/data/quick_parse.dart';
import 'package:app_remind/data/vi_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 8, 10, 0); // Thứ Ba, 10:00.

  group('Bỏ dấu tiếng Việt', () {
    test('tìm không dấu khớp có dấu và ngược lại', () {
      expect(matchesQuery('hop nhom', ['Họp nhóm dự án']), isTrue);
      expect(matchesQuery('HỌP', ['hop tuan']), isTrue);
      expect(matchesQuery('đi chợ', ['Di cho cuoi tuan']), isTrue);
      expect(matchesQuery('hop cho', ['Họp nhóm']), isFalse);
      expect(normalizeVi('Đường Ưu Tiên'), 'duong uu tien');
    });
    test('dấu rời (tổ hợp) vẫn so khớp được', () {
      expect(matchesQuery('hop', ['Họp']), isTrue);
    });
  });

  group('Thêm nhanh bằng câu tiếng Việt', () {
    test('"Họp nhóm mai 9h"', () {
      final r = parseQuickAdd('Họp nhóm mai 9h', now);
      expect(r.title, 'Họp nhóm');
      expect(r.due, DateTime(2026, 12, 9, 9));
      expect(r.ambiguous, isFalse);
    });
    test('giờ có phút và buổi', () {
      expect(parseQuickAdd('Gọi mẹ 8h30 tối nay', now).due, DateTime(2026, 12, 8, 20, 30));
      expect(parseQuickAdd('Đi bơi chiều mai 3h', now).due, DateTime(2026, 12, 9, 15));
      expect(parseQuickAdd('Nộp bài 23:15', now).due, DateTime(2026, 12, 8, 23, 15));
      expect(parseQuickAdd('Họp lúc 9 giờ 30 ngày mai', now).due, DateTime(2026, 12, 9, 9, 30));
    });
    test('tối nay không có giờ = 20:00', () {
      final r = parseQuickAdd('Xem phim tối nay', now);
      expect(r.title, 'Xem phim');
      expect(r.due, DateTime(2026, 12, 8, 20));
    });
    test('tương đối', () {
      expect(parseQuickAdd('Uống thuốc 10 phút nữa', now).due, DateTime(2026, 12, 8, 10, 10));
      expect(parseQuickAdd('Gọi lại 2 tiếng nữa', now).due, DateTime(2026, 12, 8, 12));
    });
    test('thứ và ngày tháng', () {
      expect(parseQuickAdd('Họp thứ 6 14h', now).due, DateTime(2026, 12, 11, 14));
      expect(parseQuickAdd('Đá bóng chủ nhật 7h', now).due, DateTime(2026, 12, 13, 7));
      expect(parseQuickAdd('Báo cáo thứ ba tuần sau 9h', now).due, DateTime(2026, 12, 15, 9));
      expect(parseQuickAdd('Sinh nhật Lan 25/12', now).due, DateTime(2026, 12, 25, 9));
      expect(parseQuickAdd('Đóng tiền nhà 5/1', now).due, DateTime(2027, 1, 5, 9));
      expect(parseQuickAdd('Thi 31/2', now).hasTime, isFalse, reason: 'ngày không có thật');
    });
    test('mơ hồ thì hỏi lại, không đoán', () {
      final r = parseQuickAdd('Họp mai 3h', now);
      expect(r.due, isNull);
      expect(r.candidates, [DateTime(2026, 12, 9, 3), DateTime(2026, 12, 9, 15)]);
    });
    test('5.2.1: chỉ nói giờ đã qua hôm nay thì tự chuyển sang ngày mai', () {
      final r = parseQuickAdd('Tưới cây 8h', now);
      expect(r.candidates, isEmpty);
      expect(r.due, DateTime(2026, 12, 9, 8));
      expect(r.past, isFalse);
    });
    test('"3h" lúc 10 giờ sáng: chỉ còn 15:00 hôm nay', () {
      expect(parseQuickAdd('Họp 3h', now).due, DateTime(2026, 12, 8, 15));
    });
    test('không nhầm "này", "một", "tôi", "mãi"', () {
      for (final s in ['Gửi file này', 'Mua một cái bánh', 'Tôi đi chợ', 'Nhớ mãi', 'Sang nhà bạn']) {
        final r = parseQuickAdd(s, now);
        expect(r.hasTime, isFalse, reason: s);
        expect(r.title, s);
      }
    });
    test('gõ không dấu', () {
      final r = parseQuickAdd('hop nhom toi nay 7h', now);
      expect(r.title, 'hop nhom');
      expect(r.due, DateTime(2026, 12, 8, 19));
    });
  });
}
