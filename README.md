# ReminderT: nhắc việc & ghi chú

App điện thoại (Android/iOS) viết bằng Flutter. Mục tiêu: **ghi nhanh việc cần nhớ và nhắc đúng lúc, dùng được khi không có mạng**. Dữ liệu lưu ngay trên máy (SQLite). Tài khoản và đồng bộ là tùy chọn, chỉ xuất hiện khi bạn tự cấu hình máy chủ (xem `docs/ONLINE.md`).

## Mới trong bản 5.1 ("mở app là thấy ngay ngày của mình")

* **Đáng tin hơn**: tự đặt lại lời nhắc sau khi khởi động lại máy, cập nhật app, đổi giờ hoặc múi giờ. Màn "Kiểm tra lời nhắc" chỉ ra quyền còn thiếu, kèm hướng dẫn tắt tối ưu pin theo hãng máy.
* **Giao diện Bento mềm**: màn Hôm nay dạng ô (việc tiếp theo, tiến độ, đếm ngược, thói quen), thanh tab dạng viên thuốc nổi, 6 chủ đề màu và màu theo hình nền.
* **Một chạm là xong**: vuốt phải để Xong, vuốt trái để Hoãn. Lịch ngày kéo thả có cảnh báo trùng giờ và gợi ý xếp lịch. Widget bento 2×2 / 4×2 tích xong ngay trên màn hình chính.
* **Cách nhắc**: nhắc lại đến khi bạn xác nhận, giờ yên tĩnh, thông báo "đang diễn ra", chip "Giờ quen".
* **Ghi chú masonry** có ảnh bìa và thanh định dạng nổi. **Tổng kết tuần dạng story** chia sẻ được thành ảnh. Cài đặt có ô tìm kiếm. Hướng dẫn đầu 3 bước, kèm dữ liệu mẫu xoá được bằng một chạm.
* **Hiệu năng và an toàn dữ liệu**: danh sách dựng dần (đã thử với 1000+ việc, 500+ ghi chú), vẽ khung đầu tiên trước khi đọc xong dữ liệu, chép bản sao lưu tự động ra thư mục bạn chọn.
* Ký app và phát hành Play: `docs/PHAT_HANH.md`. Danh sách cần thử trên máy thật: `docs/KIEM_TRA_TREN_MAY.md`.
* Cơ sở dữ liệu vẫn là phiên bản 8: bản 5.1 không đổi cấu trúc dữ liệu.

## Mới trong bản 5.0 (gấu trúc)

* **Gấu trúc** là nhân vật chính và biểu tượng app mới (mặt gấu trúc, nụ cười dấu tích). Nuôi được cả gấu trúc và mèo; chọn một bạn nhận Hạt nắng.
* **Riêng tư**: khoá app bằng PIN (và vân tay trên Android 9+), ghi chú bí mật được mã hoá.
* **Ghi chép**: ảnh trong ghi chú, sắp xếp checklist, tìm kiếm toàn app có bộ lọc, nhập bằng giọng nói của hệ thống, kế hoạch mẫu (ôn thi, chuyển nhà…).
* **Lên kế hoạch**: việc phụ thuộc việc khác ("chờ"), báo thức kêu to cho việc quan trọng, ngày âm lịch và đếm ngược (sinh nhật, giỗ), gom việc còn lại lúc cuối ngày, khay "chưa xếp lịch" và kéo dài khối trên lịch.
* **Nhẹ nhàng hơn**: thống kê tuần / tháng không có chuỗi ngày, chế độ "Ngày nhẹ nhàng" chỉ hiện tối đa 3 việc.
* **An toàn dữ liệu**: tự sao lưu mỗi tuần (giữ 4 bản), xuất CSV. Widget mới: đếm ngược, gấu trúc trên widget Hôm nay.
* **Trực tuyến (tùy chọn, ẩn khi chưa cấu hình)**: đồng bộ nhiều máy, danh sách chia sẻ với quyền Chủ / Được sửa / Chỉ xem, "Chia nhỏ bằng AI". Hướng dẫn: `docs/ONLINE.md`.
* Danh sách cần thử trên điện thoại thật: `docs/KIEM_TRA_TREN_MAY.md`.
* Cơ sở dữ liệu phiên bản 8, chỉ thêm bảng và cột: dữ liệu bản 4.0 giữ nguyên khi nâng cấp.

## Mới trong bản 4.0 (Góc đồng hành)

- **Góc đồng hành** (menu ⋮ hoặc chạm nhân vật ở Hôm nay): Vườn cây · Nhà thú · Bộ sưu tập. Lần đầu chọn Trồng cây / Nuôi mèo / Cả hai / Để sau; đổi lại trong Cài đặt → Góc đồng hành. Người dùng bản cũ giữ nguyên vườn và lựa chọn, không phải làm lại hướng dẫn.
- **Bé mèo**: tên (1–20 ký tự, tự gộp khoảng trắng), 5 màu lông, ngày về nhà, 3 giai đoạn (Mèo con → 60 điểm → Mèo đang lớn → 200 điểm → Mèo trưởng thành), phụ kiện, phòng, kỷ niệm. Trưởng thành vẫn tiếp tục đồng hành, không đặt lại tiến độ. Đổi tên / màu không mất tiến độ. Bé không bao giờ đói, ốm, bỏ đi hay mất đồ khi bạn vắng; không có lời nhắc chăm thú.
- **Tương tác**: chạm/vuốt để vuốt ve, chơi, cho ăn món thưởng, thay trang phục, đổi phòng và chậu cây. Vuốt ve và chơi luôn miễn phí và không cộng gì.
- **Biểu cảm**: chờ, vui, tập trung (đọc sách), ngủ, chơi, ăn, chúc mừng. Hoạt ảnh nhẹ (một bộ điều khiển), dừng khi màn bị che hoặc tab ẩn, tắt khi bật giảm chuyển động hoặc tắt "Chuyển động và hiệu ứng" (dùng hình tĩnh). Âm thanh mặc định tắt.
- **Hạt nắng** (tiền thưởng chung) và **điểm phát triển** (riêng của mèo):

  | Nguồn | Hạt nắng | Điểm phát triển | Giới hạn / ngày |
  |---|---|---|---|
  | Hoàn thành một việc (không tính "bỏ qua lần này") | 1 | 1 | 8 Hạt nắng |
  | Một thói quen đạt mục tiêu hôm nay (một lần / thói quen / ngày) | 2 | 2 | 6 |
  | Tập trung: mỗi 5 phút **thực tế** (dưới 5 phút: 0) | 1 | 1 | 24 (≈ 2 giờ) |
  | Giờ nghỉ, vuốt ve, chơi, cho ăn, mở màn | 0 | 0 | — |

  Quy tắc nằm trong `lib/data/companion_models.dart` (`RewardRules`, phiên bản 1). Một phiên tập trung vừa làm cây lớn (theo phút, như cũ) vừa cho mèo điểm khi bật cả hai; không trừ gì của cây. Hết giới hạn thì việc, thói quen và thời gian tập trung vẫn được ghi; app chỉ nhắc nhẹ một lần.
- **Chống thưởng trùng ở tầng lưu trữ**: bảng `reward_tx` có ràng buộc `UNIQUE(source, source_key)` (việc: mã việc — mỗi lần lặp là một việc riêng; thói quen: mã + ngày; tập trung: giờ bắt đầu phiên). Thưởng được ghi trong cùng giao dịch SQLite với hành động (đánh dấu xong, ghi thói quen, lưu phiên). Bỏ xong rồi xong lại, bấm nhanh, hai luồng cùng kết thúc phiên, khôi phục sao lưu đều không thưởng thêm; không thu hồi khi bỏ xong. Việc đã xong trước khi nâng cấp không được thưởng hồi tố.
- **Mua đồ**: trừ Hạt nắng và ghi sở hữu trong một giao dịch (`UPDATE … WHERE balance >= giá`), không bao giờ âm, không mua trùng đồ không tiêu hao; món thưởng lưu số lượng, chỉ trừ khi cho ăn thành công.
- **Cài đặt → Góc đồng hành**: hiện/ẩn (tắt hẳn trò chơi hoá), chọn bạn đồng hành, nhân vật chính (Bạn Mầm / mèo), hiện trên Hôm nay, hiện khi Tập trung, chuyển động, rung, âm thanh, cách nhận Hạt nắng. Ẩn không xoá dữ liệu, không đổi lời nhắc.
- **Sửa độ tin cậy**: widget cập nhật ngay khi bắt đầu / tạm dừng / kết thúc tập trung; chạm thói quen trên widget giờ hỏi số phút (thói quen tính phút) và có Hoàn tác thay vì tự ghi đủ mục tiêu; Tổng kết ngày giữ nháp khi thoát; Tổng kết có thêm phút tập trung và thành quả đồng hành.
- **Biểu tượng mới**: mặt mèo với nụ cười là dấu tích (nguồn SVG trong `branding/icon`), Android adaptive + đơn sắc, bộ iOS, màn khởi động nền xanh tím.

Cơ sở dữ liệu lên **phiên bản 7**: chỉ thêm bảng `pets`, `pet_milestones`, `wallet`, `owned_items`, `reward_tx`; không xoá hay sửa dữ liệu cũ. Sao lưu gồm thú, tiến độ, vật phẩm, số dư và giao dịch; khôi phục kiểm tra mã vật phẩm, giới hạn số, quan hệ dữ liệu trước khi thay. File sao lưu cũ (chưa có dữ liệu thú) vẫn nhập được và **giữ nguyên** thú, Hạt nắng hiện có.

Giới hạn đã biết: "hôm nay" theo giờ của điện thoại; đổi giờ máy có thể làm giới hạn ngày tính sang ngày khác, nhưng một việc / thói quen-ngày / phiên không bao giờ được thưởng hai lần. Chỉ có loài mèo (dữ liệu đã sẵn cho chó, thỏ nhưng chưa hiển thị).

## Mới trong bản 3.0 (planner dễ thương)

- **Đáng tin hơn**: nhắc thói quen là lời nhắc lặp hằng tuần do hệ điều hành giữ, không cần mở app mỗi ngày; lỗi lưu phiên tập trung được báo và có nút Thử lại; chạm thông báo mở đúng việc / thói quen / phiên tập trung kể cả khi app đã tắt; "ẩn Thói quen" tách khỏi "tắt nhắc thói quen"; thống kê thói quen tách ngày theo lịch và ngày làm thêm.
- **Giao diện mới**: tím chàm với lavender, mint, đào; nền kem (sáng) hoặc xanh than (tối); bộ biểu tượng bo tròn; bạn đồng hành **Mầm** (ẩn được trong Cài đặt); tắt được hiệu ứng, rung; Hôm nay ẩn/sắp xếp được từng mục.
- **Danh sách / dự án** (menu ⋮): tên, biểu tượng, màu, mô tả, tiến độ, lưu trữ. Mỗi việc thuộc một danh sách; nhãn vẫn dùng như cũ.
- **Lịch tuần**: màn rộng (từ 600px, ví dụ máy tính bảng xoay ngang) hiện cột giờ, kéo thả hoặc dùng nút; màn hẹp hiện danh sách. Màu theo danh sách, phân biệt khung giờ và hạn chót.
- **Kế hoạch tuần**: chọn việc quan trọng, xếp vào ngày, xem tổng thời lượng và cảnh báo ngày quá tải.
- **Nhiều mốc nhắc**: tối đa 4 mốc cho một việc (ví dụ 1 ngày trước, 30 phút trước, đúng giờ). Hoãn nhắc chỉ hoãn mốc đang đến; việc lặp mang theo các mốc sang lần sau.
- **Tổng kết ngày** (do bạn mở): việc đã xong, chọn việc còn lại để chuyển ngày (chỉ khi bấm nút), chọn tối đa 3 việc cho ngày mai, một dòng cảm nhận.
- **Khu vườn**: phút tập trung làm cây lớn lên qua 5 giai đoạn; cây không bao giờ héo; mở thêm loại cây; tắt được.
- **Sổ ghi chú**: biểu tượng và ảnh bìa màu cho từng sổ.
- **Widget Android**: "Hôm nay" (việc hôm nay, thêm nhanh, trạng thái tập trung) và "Thói quen" (chạm để mở và ghi nhận). Có chế độ ẩn nội dung trên widget.
  Thêm widget: giữ tay lên màn hình chính → Tiện ích (Widgets) → ReminderT.
- **Nhận chia sẻ (Android)**: từ app khác chọn Chia sẻ → ReminderT, xem và sửa rồi lưu thành việc hoặc ghi chú. Không gửi dữ liệu ra ngoài.
- Sao lưu gồm cả danh sách, sổ ghi chú, tổng kết ngày, khu vườn và các mốc nhắc.

Chưa có: widget và chia sẻ trên iOS (cần thêm target trong Xcode), ảnh / tệp đính kèm trong ghi chú.

## Tính năng chính (bản 2.0)

- **4 tab**: Hôm nay · Việc · Lịch · Ghi chú. Menu ⋮ có Thói quen, Tập trung, Thống kê, Thùng rác, Cài đặt.
- **Thêm nhanh**: gõ câu tiếng Việt đơn giản như "họp nhóm 3 giờ chiều mai", "nộp báo cáo thứ 6 lúc 9h", "gọi mẹ 20 phút nữa". App hiện câu tóm tắt; câu mơ hồ ("3 giờ") thì đưa chip để chọn. Có mẫu việc và tự lưu nháp.
- **Hôm nay**: lời chào, dải tuần để xem ngày khác, khu Tiếp theo (Bắt đầu / Xong / Dời lịch / Hoãn nhắc), Quá hạn (Dời hết / Xong hết), thói quen hôm nay, ghi chú đã ghim.
- **Khung giờ**: việc có thời lượng (15 phút–4 giờ) hiện thành khối trên lịch; nhắc theo giờ bắt đầu.
- **Lịch**: Ngày (dòng thời gian, kéo thả để đổi giờ, hoặc chạm khối → "Đổi giờ bắt đầu…"; chạm ô trống để thêm; cảnh báo trùng giờ), Tuần (danh sách theo ngày), Tháng (lưới).
- **Thói quen**: kiểu có/không hoặc đếm số lần, chọn ngày trong tuần, giờ nhắc, chuỗi ngày, lưới 5 tuần sửa được.
- **Tập trung**: đồng hồ Pomodoro tính từ mốc thời gian đã lưu nên không lệch khi tắt app; thông báo khi hết giờ; gắn với việc và cộng số phút.
- **Ghi chú**: màu nền, sổ tay, định dạng (tiêu đề, danh sách, checklist bấm được), xem trước, liên kết với việc.
- **Thùng rác**: việc xoá nằm 30 ngày, khôi phục hoặc xoá hẳn.
- **Tìm không cần dấu**: "hop nhom" tìm ra "Họp nhóm".
- **Cá nhân hoá**: chọn màu chủ đề, chế độ gọn, sáng/tối, bật/tắt từng tính năng.
- **Sao lưu**: gồm cả thói quen, nhật ký thói quen, phiên tập trung, mẫu, màu và sổ tay của ghi chú.

Các tính năng của bản trước (lịch lặp nâng cao, lần lặp bị lỡ, nút trên thông báo, khôi phục an toàn) vẫn giữ nguyên.

## Chạy thử

```bash
cd D:\App_Remind
flutter pub get
flutter run
flutter test          # 359 bài kiểm tra (cần sqlite3 trên máy để chạy phần cơ sở dữ liệu)
flutter run --dart-define-from-file=env/online.json   # bản có phần trực tuyến (tùy chọn)
```

Thư viện thêm ở bản 5.0: image_picker, local_auth, flutter_secure_storage, cryptography. Font Be Vietnam Pro (giấy phép OFL) nằm trong assets/fonts.

Chụp lại ảnh màn hình: `flutter test tool/screenshots_test.dart --update-goldens` và `flutter test tool/v8_shots_test.dart --update-goldens` (ảnh nằm trong tool/shots). Bảng nhân vật mèo: `flutter test tool/cat_sheet_test.dart --update-goldens`.

Biểu tượng app: nguồn SVG chỉnh được ở `branding/icon/final/*.svg`; ảnh xuất ra đã nằm trong `android/app/src/main/res/mipmap-*` và `ios/Runner/Assets.xcassets/AppIcon.appiconset`.

## Cấu trúc mã

```
lib/
  main.dart                 Khởi động, mở việc khi chạm thông báo
  app_state.dart            Trạng thái chung (Provider), thao tác nhiều việc, khôi phục
  ui/theme.dart             Hệ thống giao diện: màu, chữ, khoảng cách, bo góc, nút, thẻ
  ui/widgets.dart           Tiêu đề nhóm, trạng thái rỗng/lỗi/không có kết quả, hộp thông tin
  data/
    recurrence.dart         Quy tắc lặp và cách tính các lần lặp
    models.dart             Task, Note, Subtask, TagInfo
    database.dart           SQLite phiên bản 8 (nâng cấp an toàn từ 1–7), chống ghi đè
    v8_db.dart              Bảng và cột bản 8 (uid, changed_at, phụ thuộc, ảnh, đếm ngược…)
    lock.dart               Khoá app và mã hoá ghi chú bí mật
    deps.dart, lunar.dart, countdown.dart, period_stats.dart, auto_backup.dart, global_search.dart
    backup_format.dart      Kiểm tra file sao lưu
    notifications.dart      Đặt / huỷ thông báo, xử lý nút trên thông báo
    vi_text.dart            Bỏ dấu để tìm kiếm
    quick_parse.dart        Hiểu câu thêm nhanh
    planner_models.dart     Thói quen, tập trung, mẫu
    planner_extra.dart      Danh sách, sổ, tổng kết ngày, khu vườn, tải tuần
    platform_bridge.dart    Kênh nối với widget / chia sẻ Android
  online/                   Phần trực tuyến: cấu hình, đăng nhập, đồng bộ, chia sẻ, AI (ẩn khi chưa cấu hình)
server/supabase/            Lược đồ SQL và hàm AI cho máy chủ Supabase
android/app/src/main/kotlin MainActivity (chia sẻ, mở từ widget), Widgets.kt
  screens/                  Các màn hình, thẻ việc, bảng chọn giờ, bảng lặp
test/                       Kiểm thử dữ liệu, lịch lặp, sao lưu, bố cục, trợ năng
```
