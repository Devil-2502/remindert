# ReminderT 1.0: đưa app lên Google Play

Làm trên máy Windows có Flutter, trong thư mục `D:\App_Remind`, bằng PowerShell. Đi lần lượt từ trên xuống. Các tài liệu đi kèm:

- `docs/CHINH_SACH_BAO_MAT.md` và `docs/privacy_policy.html`: chính sách quyền riêng tư (cần một đường link công khai).
- `docs/MO_TA_CUA_HANG.md`: tên app, mô tả ngắn, mô tả đầy đủ (tiếng Việt và tiếng Anh).
- `docs/AN_TOAN_DU_LIEU.md`: cách trả lời mục An toàn dữ liệu và các khai báo quyền.

## 1. Tạo khoá ký (một lần, giữ thật kỹ)

```powershell
mkdir D:\keys
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkey -v `
  -keystore D:\keys\remindert-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

- Đặt mật khẩu mạnh và ghi lại. Các câu hỏi về tên, tổ chức có thể trả lời ngắn.
- Không để file `.jks` trong thư mục dự án. Sao lưu nó ra USB hoặc trình quản lý mật khẩu.
- Mất khoá này thì vẫn xin Google đặt lại được (nhờ Play App Signing ở bước 5), nhưng mất vài ngày.

Tạo file `android\key.properties` (đã nằm trong `.gitignore`, không gửi cho ai):

```properties
storePassword=<mật khẩu kho khoá>
keyPassword=<mật khẩu khoá>
keyAlias=upload
storeFile=D:/keys/remindert-upload.jks
```

`android/app/build.gradle.kts` tự đọc file này. Không có file thì bản release ký bằng khoá debug, và bản đó không được tải lên Play.

## 2. Thêm SHA-1 của khoá mới cho Google đăng nhập

Đăng nhập Google và sao lưu Drive chỉ chạy khi SHA-1 của khoá ký đã có trong Google Cloud.

```powershell
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -list -v -keystore D:\keys\remindert-upload.jks -alias upload
```

1. Chép dòng `SHA1:`.
2. Mở Google Cloud Console, chọn dự án của app, vào APIs & Services > Credentials.
3. Tạo thêm một OAuth client loại Android:
   - Package `com.appremind.app_remind`.
   - SHA-1 vừa chép.
   - Giữ nguyên client debug cũ để vẫn chạy thử được.
4. Sau bước 5, Play cấp thêm khoá ký thật. Vào Play Console, mục Kiểm tra và phát hành > Thiết lập > Tính toàn vẹn của ứng dụng, chép **SHA-1 của khoá ký ứng dụng**. Tạo thêm một OAuth client Android nữa với SHA-1 đó. Thiếu bước này thì bản tải từ Play sẽ không đăng nhập Google được.
5. Màn hình đồng ý OAuth (OAuth consent screen): chuyển trạng thái từ **Testing** sang **In production**.
   - Phạm vi `drive.appdata` không thuộc nhóm nhạy cảm, nên Google không bắt xác minh.
   - Cần điền link chính sách quyền riêng tư (bước 4) và link trang chủ. Trang chủ có thể dùng chính trang chính sách.

## 3. Build gói nộp

Phiên bản lấy từ `version:` trong `pubspec.yaml` (hiện `1.0.0+4016`). Số sau dấu `+` (versionCode) phải tăng ở mỗi lần tải lên, và phải lớn hơn bản đang cài trên điện thoại thì mới cài đè được (điện thoại của bạn đang có 4015). Khi đổi phiên bản, sửa luôn `lib/version.dart` cho khớp.

```powershell
flutter clean
flutter pub get
flutter test
flutter build appbundle --release --dart-define-from-file=env/google.json --obfuscate --split-debug-info=build\symbols\1.0.0
```

- Kết quả: `build\app\outputs\bundle\release\app-release.aab`.
- Giữ lại thư mục `build\symbols\<phiên bản>` (chép ra ngoài `build`, vì `flutter clean` sẽ xoá). Thư mục này cần để đọc báo lỗi của bản đã làm rối tên.
- Thiếu `--dart-define-from-file=env/google.json` thì app không đăng nhập Google được.

## 4. Chính sách quyền riêng tư (link công khai)

Play bắt buộc có link này. Cách nhanh nhất là dùng Google Sites (miễn phí):

1. Mở sites.google.com, tạo trang mới, đặt tên "ReminderT – Chính sách quyền riêng tư".
2. Dán nội dung `docs/CHINH_SACH_BAO_MAT.md` (đã có cả bản tiếng Anh bên dưới).
3. Điền email liên hệ của bạn vào chỗ `<email liên hệ>`.
4. Bấm Xuất bản, rồi chép link.

Nếu muốn dùng GitHub Pages: tải `docs/privacy_policy.html` lên một kho công khai và bật Pages.

## 5. Tạo app trên Play Console

1. Tạo ứng dụng:
   - Tên: ReminderT.
   - Ngôn ngữ mặc định: Tiếng Việt.
   - Loại: Ứng dụng, Miễn phí.
2. Giữ **Play App Signing** (mặc định). Khoá ở bước 1 trở thành khoá tải lên.
3. Mục "Thiết lập ứng dụng" (App content):
   - Chính sách quyền riêng tư: link ở bước 4.
   - Quyền truy cập ứng dụng: "Mọi chức năng đều dùng được, không cần đăng nhập".
   - Quảng cáo: Không có.
   - Phân loại nội dung: ứng dụng Năng suất. Trả lời "Không" cho bạo lực, nội dung người lớn và cờ bạc. App không có mua bán.
   - Đối tượng mục tiêu: từ 13 tuổi trở lên. Chọn dưới 13 sẽ kéo theo chính sách Gia đình.
   - An toàn dữ liệu: theo `docs/AN_TOAN_DU_LIEU.md`.
   - Quyền toàn màn hình và báo thức chính xác: theo `docs/AN_TOAN_DU_LIEU.md`, mục Khai báo quyền.
4. Trang cửa hàng: theo `docs/MO_TA_CUA_HANG.md`.
   - Biểu tượng 512×512 lấy từ `branding/icon/final`.
   - Ảnh bìa 1024×500.
   - Từ 2 đến 8 ảnh chụp điện thoại.
5. Chọn quốc gia: Việt Nam, thêm nước khác tuỳ bạn. Tiếng Anh sẽ có ở bản 5.6.

## 6. Thử nghiệm kín (bắt buộc với tài khoản cá nhân mới)

Tài khoản nhà phát triển cá nhân tạo sau 13/11/2023 phải chạy **thử nghiệm kín với ít nhất 12 người thử, liên tục 14 ngày** thì mới được xin phát hành chính thức.

1. Mục Thử nghiệm > Thử nghiệm kín > tạo kênh, tải `app-release.aab` lên.
2. Thêm danh sách email người thử (bạn bè, gia đình), tối thiểu 12 người. Mỗi người phải bấm link tham gia và cài app từ Play.
3. Giữ cả 12 người tham gia đủ 14 ngày. Trong thời gian này nên cập nhật một hai bản sửa lỗi.
4. Hết 14 ngày, vào Bảng điều khiển > Đăng ký quyền truy cập bản phát hành chính thức và trả lời bảng hỏi.
5. Được duyệt thì đẩy bản lên Sản xuất (Production).

## 7. Mỗi lần cập nhật

1. Tăng `version:` trong `pubspec.yaml` và sửa `lib/version.dart`.
2. Chạy `flutter test`.
3. Build như bước 3 và giữ `build\symbols`.
4. Tải lên kênh thử nghiệm, cài đè trên máy thật, xem dữ liệu còn nguyên rồi mới phát hành.

Người dùng gửi báo lỗi (Cài đặt > Giới thiệu > Nhật ký lỗi) thì báo lỗi là chữ thường, đọc được ngay. Nếu trong đó có tên hàm bị làm rối, dùng `flutter symbolize -i <file> -d build\symbols\<phiên bản>\app.android-arm64.symbols`.

## 8. Đo kích thước và thời gian mở (tuỳ chọn)

- Kích thước: `flutter build apk --release --target-platform android-arm64 --analyze-size --dart-define-from-file=env/google.json`.
- Thời gian mở: Cài đặt > Giới thiệu > "Thời gian mở app lần gần nhất", hoặc `adb shell am start -W -n com.appremind.app_remind/.MainActivity`.
