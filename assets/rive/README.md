# Thư mục hoạt ảnh Rive (`.riv`) cho ReminderT

ReminderT hỗ trợ **tự động nạp file Rive (`.riv`)** bạn xuất từ Rive Desktop!

## Cách gắn nhân vật Rive của bạn vào app
1. Mở app **Rive Desktop**, thiết kế hoặc Remix nhân vật từ Rive Community.
2. Đặt tên State Machine là **`PetStateMachine`** (hoặc bất kỳ State Machine đầu tiên nào trong Artboard).
3. Khai báo các Input (tùy chọn — app sẽ tự nhận input nào có mặt):
   - `mood` *(Number)*: `0` = bình thường (`idle`), `1` = vui (`happy`), `2` = ngủ (`sleep`), `3` = tập trung (`focus`), `4` = ăn (`eat`), `5` = chơi (`play`), `6` = ăn mừng (`celebrate`).
   - `isPetting` *(Boolean)*: `true` khi người dùng đang xoa đầu nhân vật.
   - `lookX` *(Number, -1.0 → 1.0)* & `lookY` *(Number, -1.0 → 1.0)*: hướng nhìn theo ngón tay vuốt.
   - `tap` *(Trigger)*: kích hoạt mỗi lần chạm nhân vật.
4. Bấm **Export → .riv (for newest runtime)** và đặt tên file theo mã loài rồi thả vào thư mục này (`assets/rive/`):
   - `panda.riv` — Gấu trúc
   - `cat.riv` — Mèo
   - `dog.riv` — Cún
   - `rabbit.riv` — Thỏ
   - `fox.riv` — Cáo
   - `capybara.riv` — Capybara
   - `otter.riv` — Rái cá
   - `owl.riv` — Cú mèo
5. Chạy lại app (`flutter run` hoặc `flutter build apk`) — loài nào có file `.riv` trong thư mục này sẽ **tự động phát hoạt ảnh Rive**, các loài chưa có file `.riv` sẽ tự dùng bộ **3D Plush Studio** có sẵn trong `assets/pets_3d/`.
