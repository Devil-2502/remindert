# ReminderT 5.2: việc cần thử trên điện thoại thật

Kiểm thử tự động chạy trong máy ảo không có Android. Những gì ghi dưới đây
**chỉ kiểm được trên điện thoại thật**. Đánh dấu [x] khi đã thử xong; mục nào
lỗi, ghi lại tên máy + phiên bản Android + mô tả và gửi cho Claude.

Mẹo: hầu hết mục ở phần 2 làm nhanh nhất qua **Cài đặt > Kiểm tra lời nhắc**.

## 0. Build

```
cd D:\App_Remind
flutter pub get
flutter analyze
flutter test
flutter build apk --debug          # cài: flutter install, hoặc copy APK sang máy
flutter build apk --release --split-per-abi   # bản nhẹ để thử tốc độ
```

APK nằm ở `build\app\outputs\flutter-apk\`. Nếu lỗi Kotlin ở `Background.kt`,
`MainActivity.kt` hoặc `Widgets.kt`, gửi nguyên văn lỗi cho Claude.

## 1. Nâng cấp không mất dữ liệu (quan trọng nhất)

- [ ] Trước khi cài 5.1: trong bản đang dùng, Cài đặt > Sao lưu ra file. Giữ file này.
- [ ] Cài 5.1 **đè lên** (không gỡ bản cũ).
- [ ] Việc, ghi chú (kể cả bí mật, ảnh), thói quen, danh sách, đếm ngược, gấu trúc và đồ đã mua còn đủ.
- [ ] Cài đặt > Kiểm tra lời nhắc > "Lần đặt lại gần đây" có dòng **"Sau khi cập nhật app"**.

## 2. Lời nhắc và báo thức

Thông báo đúng giờ
- [ ] Kiểm tra lời nhắc > "Gửi thông báo thử ngay": thông báo hiện, có âm thanh.
- [ ] Chạm vào thông báo thử: app mở **màn Kiểm tra lời nhắc** với dòng xanh "Bạn vừa chạm vào thông báo thử".
- [ ] "Nhắc thử sau 1 phút", rồi **vuốt tắt app** khỏi đa nhiệm và **khoá màn hình**: thông báo đến đúng phút.
- [ ] Chạm thông báo đó khi app đang tắt hẳn: app mở đúng màn Kiểm tra lời nhắc.
- [ ] Việc thật có giờ nhắc: chạm thông báo mở **đúng việc đó** (cả khi app đang tắt).
- [ ] Nút Xong / Hoãn 10 phút trên thông báo khi app tắt: mở app ra thấy việc đã xong / đã hoãn.

Báo thức
- [ ] "Báo thức thử sau 1 phút", khoá màn hình: kêu liên tục, **hiện toàn màn hình trên màn khoá**, bấm Xong thì tắt.
- [ ] Tắt quyền "Báo thức và lời nhắc": màn Kiểm tra hiện mục đỏ, nút "Cho phép" mở đúng trang cài đặt; bật lại rồi quay về app, mục chuyển xanh.

Đặt lại lịch nhắc tự động (mới trong 5.1)
- [ ] Đặt một việc nhắc sau 10 phút. **Khởi động lại điện thoại**, không mở app: thông báo vẫn đến đúng giờ.
      Mở app > Kiểm tra lời nhắc: có dòng "Sau khi khởi động lại máy".
- [ ] Đặt việc nhắc lúc 15:00, rồi trong cài đặt điện thoại tắt giờ tự động và **đổi múi giờ** (vd. sang Tokyo): lời nhắc đến lúc 15:00 theo giờ đang hiện trên máy. Nhật ký có dòng "Sau khi đổi múi giờ". Đổi lại múi giờ cũ.
- [ ] **Đổi giờ** trên máy (lùi/tiến 1 giờ): nhật ký có dòng "Sau khi đổi giờ trên máy", lời nhắc vẫn đúng.
- [ ] Việc lặp hằng ngày, tắt máy qua đêm: sáng ra lời nhắc của ngày mới vẫn đến.

Pin theo hãng
- [ ] Kiểm tra lời nhắc > "Hướng dẫn theo hãng": tự chọn đúng hãng máy của bạn.
- [ ] Nút "Mở cài đặt trên máy này" mở được trang Tự khởi chạy / Pin của hãng (Xiaomi, Oppo, Vivo, Samsung, Realme). Nếu không, app báo và mở trang thông tin ReminderT.
- [ ] Làm theo hướng dẫn rồi "Nhắc thử sau 1 phút" với app đã tắt: thông báo đến.

## 3. Widget

- [ ] Thêm widget Hôm nay, Thói quen, Đếm ngược ra màn hình chính.
- [ ] Bấm ô tích trên widget Hôm nay: việc xong ngay trên widget, không mở app (xem 3b).
- [ ] Qua nửa đêm: widget chuyển sang ngày mới. Khởi động lại máy: widget vẫn đúng.

### 3b. Widget 5.1 (tích tại chỗ, bento)

- [ ] Vuốt tắt app khỏi đa nhiệm. Trên widget Hôm nay bấm ○ một việc: việc biến mất ngay, hiện dòng "Đã xong … · Hoàn tác".
- [ ] Mở app: việc đó đã xong (đúng giờ xong), việc lặp chỉ sinh đúng một lần kế tiếp, lời nhắc của việc đó đã bị huỷ.
- [ ] Bấm "Hoàn tác" trong 2 phút: việc quay lại, lời nhắc được đặt lại. Sau 2 phút dòng Hoàn tác tự ẩn.
- [ ] Thêm widget "Bento hôm nay": cỡ 2×2 (số việc còn lại + việc kế tiếp) và kéo rộng 4×2 (2 việc + "+ Thêm nhanh").
- [ ] Android 12+: đổi hình nền, màu widget đổi theo. Bật chế độ tối: widget tối theo.

### 3c. Cách nhắc (Cài đặt > Nhắc nhở > Cách nhắc)

- [ ] Bật "Nhắc lại" 5 phút, tối đa 3 lần: không chạm vào thông báo thì nó báo lại 3 lần; chạm hoặc bấm Xong / Hoãn thì dừng.
- [ ] Giờ yên tĩnh 22:00–07:00: việc thường đặt 23:00 sẽ báo lúc 07:00, gom chung; việc ưu tiên cao và báo thức vẫn kêu đúng giờ.
- [ ] Việc có thời lượng (vd 9:00, 45 phút): lúc 9:00 có thông báo im lặng "đang diễn ra" đếm ngược, có nút Xong, tự ẩn khi hết giờ.
- [ ] Bắt đầu tập trung: có thông báo đang diễn ra; tạm dừng / kết thúc thì nó đổi / biến mất.
- [ ] Đặt nhắc lúc 6:30 cho 3 việc trở lên: ô Thêm nhanh có chip "Giờ quen 06:30".

### 3d. GĐ6: ghi chú, tổng kết tuần, hướng dẫn

- [ ] Cài mới (hoặc xoá dữ liệu app): hướng dẫn 3 bước hiện toàn màn hình, "Bỏ qua" ở bước 1–2 vào thẳng app.
- [ ] Bật "Thêm dữ liệu mẫu": có 5 việc, 2 ghi chú, 1 thói quen. Bấm "Xoá dữ liệu mẫu" trên Hôm nay: chỉ các mục mẫu biến mất.
- [ ] Thống kê > "Xem tổng kết dạng story" > Chia sẻ: bảng Chia sẻ của Android hiện ảnh, gửi qua Zalo / Messenger được. "Lưu ảnh" lưu ra file PNG.
- [ ] Thứ Hai: Hôm nay có lời mời xem tổng kết tuần trước; "Để sau" thì ẩn đến tuần sau.
- [ ] Ghi chú có ảnh: thẻ hiện ảnh bìa. 500+ ghi chú vẫn cuộn mượt.
- [ ] Cài đặt: gõ "sao luu" (không dấu) chỉ còn nhóm Dữ liệu. Giới thiệu > Giấy phép mở được.

### 3e. GĐ7: hiệu năng, sao lưu ra thư mục, bản phát hành

- [ ] Bản release (`docs/PHAT_HANH.md`): đóng hẳn app, mở lại 3 lần, ghi số trong Cài đặt > Giới thiệu > "Thời gian mở app".
- [ ] Ghi dung lượng file `app-arm64-v8a-release.apk`.
- [ ] Cài đặt > Dữ liệu > "Chép bản tự động ra thư mục": chọn thư mục Download. Kiểm tra trong thư mục có file `ReminderT_tu_dong_….json`.
- [ ] Bật TalkBack: đi qua Hôm nay, Việc, Ghi chú; mọi nút đọc được tên, không có nút "không có nhãn".
- [ ] Chữ hệ thống lớn nhất và màn hình nhỏ: không có chữ bị cắt, nút bị che.

## 4. Khoá app và ghi chú bí mật

- [ ] Đặt PIN, khoá, mở bằng PIN và vân tay (Android 9 trở lên). Nhập sai 5 lần: phải chờ.
- [ ] Ghi chú bí mật không hiện trong tìm kiếm, widget, file CSV.

## 5. Giọng nói, ảnh, chia sẻ

- [ ] Micro khi thêm nhanh (dịch vụ giọng nói của Google; máy không có thì app báo rõ).
- [ ] Ảnh trong ghi chú từ máy ảnh và thư viện; sao lưu rồi khôi phục vẫn còn ảnh.
- [ ] Chia sẻ chữ từ app khác vào ReminderT.

## 6. Sao lưu / khôi phục

- [ ] Cài đặt > Sao lưu ra file, xoá vài việc, Khôi phục: dữ liệu về đúng như lúc sao lưu.
- [ ] Sau khôi phục, nhật ký đặt lại có dòng "Sau khi khôi phục dữ liệu" và lời nhắc vẫn đến.

## 7. Giao diện

- [ ] Chữ hệ thống 200%, màn hình nhỏ, chế độ tối: không chữ bị cắt hay nút bị che.
- [ ] Biểu tượng và màn khởi động (sáng và tối).

## 8. Bản 5.2

### 8a. Độ tin cậy lời nhắc

- [ ] Cập nhật từ 5.1 lên 5.2 (cài đè): mở Cài đặt > Nhắc nhở > Kiểm tra lời nhắc, nhật ký có dòng "Sau khi cập nhật app". Các lời nhắc cũ vẫn kêu đúng giờ.
- [ ] Tạo một việc nhắc sau 20 ngày: ngay lúc này "Kiểm tra lời nhắc" chưa tính nó (app chỉ hẹn sẵn 14 ngày tới). Không cần chờ 6 ngày: đổi ngày trên máy lên 7 ngày sau, mở app, lời nhắc đó đã được hẹn (nhật ký có "Nạp lời nhắc cho những ngày tới"). Nhớ đổi ngày về lại.
- [ ] Có thông báo nhắc đang nằm trên khay, vào Cài đặt > Nhắc nhở > Cách nhắc đổi "Nhắc lại" sang 5 phút: thông báo trên khay vẫn còn (bản 5.1 bị xoá mất).
- [ ] Tắt hẳn app (vuốt khỏi danh sách app gần đây). Khi có thông báo nhắc, bấm Xong trên thông báo: widget Hôm nay bỏ việc đó trong vài giây, không cần mở app.
- [ ] Khởi động lại máy khi có khoảng 30 việc trở lên: các lời nhắc vẫn kêu, nhật ký có "Sau khi khởi động lại máy".

### 8b. Thói quen

- [ ] Thói quen nhắc lúc 23:00, bật giờ yên tĩnh 22:00–07:00: thông báo đến lúc 07:00 sáng hôm sau.
- [ ] Thông báo thói quen có nút "Đã làm" (thói quen phút: "Đã làm 10 phút"). Bấm khi app đang tắt: mở app thấy đã ghi, và hôm đó không nhắc lại.
- [ ] Khi đã bật "Nhắc chính xác", thông báo thói quen đến đúng phút (không trễ vài chục phút).

### 8c. Mở lại app và Cài đặt

- [ ] Chuyển qua app khác rồi quay lại nhiều lần trong vài phút: app quay lại nhanh, không giật.
- [ ] Cài đặt: nhóm "Nhắc nhở" nằm trên cùng, gồm Kiểm tra lời nhắc, quyền, Cách nhắc, Báo thức, và nhắc thói quen / tập trung / gom cuối ngày. Gõ "yen tinh" vào ô tìm thì ra nhóm này.

### 8d. Lịch trên máy (Google Calendar)

- [ ] Cài đặt > Tính năng > bật "Hiện lịch trên máy": Android hỏi quyền "Lịch". Cho phép thì tab Lịch hiện sự kiện Google Calendar: sự kiện có giờ nằm ở làn bên phải dòng thời gian, sự kiện cả ngày là chip phía trên.
- [ ] Từ chối quyền: công tắc vẫn tắt, có thông báo kèm nút "Mở cài đặt".
- [ ] Sự kiện cả ngày (sinh nhật) hiện đúng ngày, không lệch sang ngày trước hay sau.
- [ ] Chạm vào sự kiện: thấy giờ, lịch, địa điểm. Bấm "Tạo việc từ sự kiện" thì mở màn việc mới đã điền sẵn tên và giờ.
- [ ] Thêm một sự kiện trong app Google Calendar, quay lại ReminderT: sự kiện mới hiện ra.
- [ ] Lịch tuần và lịch tháng có dòng sự kiện; ô ngày trong lịch tháng có chấm vuông khi có sự kiện.

### 8e. Lối tắt

- [ ] Nhấn giữ biểu tượng ReminderT: có 4 lối tắt Thêm việc, Nói, Ghi chú, Tập trung. Mỗi cái mở đúng chỗ, kể cả khi app đang tắt.
- [ ] Kéo thanh thông báo xuống, bấm bút chì, kéo ô "Thêm việc" vào. Chạm ô: mở khung thêm nhanh. Khi máy đang khoá thì hỏi mở khoá trước.

## Ghi kết quả

| Máy | Android | Mục lỗi | Ghi chú |
|-----|---------|---------|---------|
|     |         |         |         |

## 9. Bản 5.4

Build bằng `flutter build apk --debug --dart-define-from-file=env/google.json` để có phần Google.

### 9a. Màu và ảnh nền

- [ ] Cài đặt, Giao diện, "Tạo chủ đề": đổi màu chính, nhấn "Lưu và dùng". App đổi màu ngay, chủ đề hiện trong "Chủ đề của tôi".
- [ ] Bật chế độ tối: màu tối tự tạo nhìn rõ chữ. Chọn màu nền quá nhạt / quá tối: có cảnh báo tương phản.
- [ ] "Chia sẻ mã" rồi "Nhập mã chủ đề" trên máy khác (hoặc sau khi xoá chủ đề): ra đúng màu.
- [ ] Chọn ảnh nền, kéo độ mờ / độ tối. "Chỉ màn Hôm nay" và "Mọi màn" đều đọc rõ chữ.
- [ ] Sổ ghi chú: chọn màu sổ, banner và chip đổi theo.

### 9b. Google

- [ ] Cài đặt, Dữ liệu, Google: "Đăng nhập Google". Chọn tài khoản, đồng ý quyền Drive.
- [ ] "Sao lưu ngay": báo đã sao lưu. Mở lại app hôm sau: tự sao lưu (giờ ghi trong màn Google).
- [ ] "Khôi phục từ Drive": danh sách bản sao lưu, chọn một bản, dữ liệu về đúng.
- [ ] Bật "Hiện việc trong Google Calendar", chọn lịch Google. Vài phút sau, việc có giờ hiện trong app Google Calendar. Sửa giờ / xong / xoá việc thì sự kiện đổi theo.
- [ ] Bỏ liên kết: sao lưu tự động dừng, dữ liệu trên máy giữ nguyên.

### 9c. Đính kèm

- [ ] Sửa việc, Thêm chi tiết, Đính kèm: thêm ảnh, chụp ảnh, chọn tệp PDF. Dòng việc có biểu tượng kẹp giấy.
- [ ] Ghi âm: lần đầu hỏi quyền micro, ghi 5 giây, Xong. Bấm nút phát nghe lại được.
- [ ] Việc mới (chưa lưu) thêm tệp rồi Lưu: tệp vẫn còn khi mở lại.
- [ ] Chạm tệp PDF: mở bằng app đọc PDF. Menu "Chia sẻ" gửi được qua Zalo / Gmail.
- [ ] Sao lưu ra file rồi khôi phục: tệp đính kèm vẫn mở được.

### 9d. Nhắc theo ngữ cảnh

- [ ] Việc A chọn "Khi cắm sạc". Tắt app, cắm sạc: trong vài phút có thông báo việc A (Android có thể trễ một chút). Rút ra cắm lại ngay: không nhắc lại trong 3 giờ.
- [ ] Việc B chọn "Khi nối Bluetooth…": hỏi quyền "Thiết bị ở gần", chọn tai nghe / xe. Tắt app, nối thiết bị: có thông báo việc B.
- [ ] Đánh dấu xong việc A, B: lần sau cắm sạc / nối không còn nhắc.

### 9e. Xuất và thống kê

- [ ] Cài đặt, Dữ liệu, "Xuất PDF hoặc lịch .ics": PDF mở được, tiếng Việt đúng dấu, có ô tích.
- [ ] Tệp .ics nhập vào Google Calendar (trên máy tính: Cài đặt, Nhập) ra đúng giờ, việc lặp vẫn lặp.
- [ ] Thống kê: có lưới giờ theo thứ, "Đúng hạn", "Theo nhãn", bản đồ 6 tháng (cuộn ngang được).

## 10. Bản 5.4.1

- [ ] Cài đặt, Giao diện, "Phông chữ": chọn lần lượt vài phông (Nunito, Mali, Lora). Cả app đổi ngay, chữ có dấu (ơ, ư, ạ, ễ) hiện đúng. Tắt mạng rồi mở lại app: phông vẫn giữ.
- [ ] "Mẫu có sẵn": chọn một mẫu, đổi "Màu thẻ" và "Màu hoàn thành", Lưu và dùng. Thẻ việc trên Hôm nay đổi màu, dấu tích việc xong đổi màu. Chuyển sang chế độ Tối: vẫn dễ đọc.
- [ ] Bảng chọn màu: mục "Kho màu" có 6 nhóm; chọn một màu rồi mở lại bảng: màu đó nằm ở "Màu vừa dùng".
- [ ] Chép mã chủ đề (bắt đầu bằng RT2-) gửi sang máy khác, "Nhập mã chủ đề": ra đúng màu, kể cả màu thẻ.
- [ ] Việc có tệp đính kèm lớn (video trên 50 MB): Sao lưu ra file vẫn xong nhanh, báo bỏ qua tệp lớn.
- [ ] Nhắc khi cắm sạc: thông báo có nút "Để lần sau"; bấm thì thông báo tắt, lần cắm sạc sau vẫn nhắc.
- [ ] Việc lặp có tệp đính kèm: đánh dấu xong, lần lặp sau vẫn có tệp. Tìm kiếm theo tên tệp ra đúng việc.

## 11. Bản 5.5

### 11a. Nhập việc từ app khác

- [ ] Cài đặt, Dữ liệu, "Nhập việc từ app khác", "Chọn tệp":
  - Chọn một tệp .ics xuất từ Google Calendar.
  - Màn xem trước hiện đúng tên, giờ, thời lượng.
  - Sự kiện đã qua được bỏ chọn sẵn.
  - Bấm "Thêm N việc": việc hiện trên Lịch đúng giờ, việc lặp vẫn lặp.
- [ ] Tệp Tasks.json (Google Takeout, mục Tasks): việc có hạn vào lúc 9:00, việc đã xong bỏ chọn sẵn.
- [ ] Tệp CSV xuất từ Todoist: nhãn @, mức ưu tiên p1 và hạn "tomorrow 9am" đọc đúng.
- [ ] "Dán danh sách chữ": dán 3 dòng như "- mai 9h họp", ra 3 việc đúng giờ.

### 11b. Mật khẩu sao lưu

- [ ] Cài đặt, Dữ liệu, "Mật khẩu cho bản sao lưu": đặt mật khẩu 6 ký tự trở lên.
- [ ] Sao lưu ra file. Mở file bằng app ghi chú trên máy tính: không thấy tên việc nào.
- [ ] Khôi phục chính file đó trên máy này: không hỏi mật khẩu.
- [ ] Bỏ mật khẩu rồi khôi phục file đó: hỏi mật khẩu. Gõ sai thì báo sai, gõ đúng thì khôi phục được.
- [ ] Sao lưu Google Drive khi đã đặt mật khẩu, rồi khôi phục từ Drive: chạy bình thường.

### 11c. Nhật ký lỗi

- [ ] Cài đặt, Giới thiệu, "Nhật ký lỗi và gửi báo lỗi": thường là "Chưa ghi nhận lỗi nào".
- [ ] Nếu có lỗi: "Gửi báo lỗi" mở bảng Chia sẻ với tệp ReminderT_bao_loi.txt.
- [ ] Lần mở app sau khi có lỗi: hiện một thanh báo nhỏ có nút "Xem", chỉ hiện một lần.

### 11d. Widget theo màu app và mẹo

- [ ] Cài đặt, Trải nghiệm, bật "Widget dùng màu của app", rồi đổi sang chủ đề màu khác: các widget đổi màu theo trong vài giây. Kiểm tra cả widget Hôm nay, ô vuông (bento), Thói quen, Đếm ngược, Bạn đồng hành.
- [ ] Chuyển máy sang chế độ tối: widget dùng bộ màu tối của chủ đề. Tắt công tắc: widget về màu hệ thống.
- [ ] Mở app hôm sau: có thanh "Mẹo: …" ở cuối màn hình, bấm "Mẹo khác" mở danh sách mẹo. Tắt "Hiện mẹo khi mở app": không còn hiện.
