/// 5.4.1: phông chữ người dùng chọn trong Cài đặt > Giao diện.
///
/// Mọi phông đều có sẵn trong app (chạy được khi không có mạng), có đủ dấu
/// tiếng Việt, giấy phép SIL OFL (assets/fonts/licenses).
class AppFont {
  const AppFont(this.id, this.name, this.family, this.note, {this.license, this.tabular = true});

  /// Mã lưu trong cài đặt `font`.
  final String id;

  /// Tên hiện cho người dùng.
  final String name;

  /// Tên họ phông trong pubspec.yaml; null = phông mặc định của điện thoại.
  final String? family;

  /// Mô tả ngắn: phông này hợp với ai.
  final String note;

  /// Tệp giấy phép trong assets/fonts/licenses (null = không cần / đã có sẵn).
  final String? license;

  /// Bật chữ số đều (tnum) cho cả app được không. Lora đổi cả dấu cách sang
  /// bề rộng cố định khi bật tnum, làm chữ thưa hẳn ra, nên tắt cho Lora.
  final bool tabular;
}

const defaultFontId = 'bevietnam';

const appFonts = <AppFont>[
  AppFont(defaultFontId, 'Be Vietnam Pro', 'BeVietnamPro', 'Mặc định, dấu rõ, gọn gàng'),
  AppFont('nunito', 'Nunito', 'Nunito', 'Bo tròn, thân thiện', license: 'nunito'),
  AppFont('quicksand', 'Quicksand', 'Quicksand', 'Mảnh, nhẹ nhàng', license: 'quicksand'),
  AppFont('lexend', 'Lexend', 'Lexend', 'Thoáng, dễ đọc khi lướt nhanh', license: 'lexend'),
  AppFont('montserrat', 'Montserrat', 'Montserrat', 'Hiện đại, chữ rộng', license: 'montserrat'),
  AppFont('baloo', 'Baloo 2', 'Baloo2', 'Tròn đầy, vui mắt', license: 'baloo2'),
  AppFont('lora', 'Lora', 'Lora', 'Có chân, như đọc sách', license: 'lora', tabular: false),
  AppFont('mali', 'Mali', 'Mali', 'Viết tay dễ thương', license: 'mali'),
  AppFont('patrick', 'Patrick Hand', 'PatrickHand', 'Chữ viết tay như sổ tay', license: 'patrickhand'),
  AppFont('system', 'Phông của máy', null, 'Giống các app khác trên điện thoại'),
];

AppFont fontById(String? id) {
  for (final f in appFonts) {
    if (f.id == id) return f;
  }
  return appFonts.first;
}
