import 'package:app_remind/ui/note_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Đổi kiểu dòng: tiêu đề, gạch đầu dòng, checklist; bấm lại thì bỏ', () {
    var (t, c) = toggleLineKind('Đi chợ\nSữa', 9, LineKind.todo);
    expect(t, 'Đi chợ\n- [ ] Sữa');
    expect(c, 15);
    (t, c) = toggleLineKind(t, 15, LineKind.todo);
    expect(t, 'Đi chợ\nSữa');
    (t, _) = toggleLineKind('Đi chợ\nSữa', 2, LineKind.heading);
    expect(t, '# Đi chợ\nSữa');
    (t, _) = toggleLineKind('- [ ] Sữa', 3, LineKind.bullet);
    expect(t, '- Sữa');
  });

  test('Đánh dấu mục checklist theo dòng', () {
    expect(toggleTodoAt('a\n- [ ] Sữa\n- [x] Trứng', 1), 'a\n- [x] Sữa\n- [x] Trứng');
    expect(toggleTodoAt('a\n- [ ] Sữa\n- [x] Trứng', 2), 'a\n- [ ] Sữa\n- [ ] Trứng');
    expect(toggleTodoAt('a', 5), 'a');
  });

  test('Xuống dòng trong danh sách tự thêm ký hiệu; mục trống thì kết thúc', () {
    expect(continueList('- [x] Sữa', '- [x] Sữa\n', 10), ('- [x] Sữa\n- [ ] ', 16));
    expect(continueList('- Sữa', '- Sữa\n', 6), ('- Sữa\n- ', 8));
    expect(continueList('- Sữa\n- ', '- Sữa\n- \n', 9), ('- Sữa\n', 6));
    expect(continueList('Sữa', 'Sữa\n', 4), isNull);
  });
}
