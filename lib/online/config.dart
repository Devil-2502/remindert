/// Cấu hình phần trực tuyến (GĐ7).
///
/// Mọi giá trị đọc lúc biên dịch từ `--dart-define-from-file=env/online.json`.
/// Không có tệp đó thì mọi thứ rỗng, và toàn bộ phần trực tuyến bị ẩn: ứng
/// dụng chạy y như bản ngoại tuyến. Chỉ đặt khóa công khai (anon key) ở đây;
/// khóa bí mật (service role, khóa Claude) chỉ nằm trên máy chủ.
library;

class OnlineConfig {
  const OnlineConfig({this.supabaseUrl = '', this.anonKey = '', this.aiProxyUrl = ''});

  /// Đọc từ biến biên dịch.
  static const fromEnv = OnlineConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    anonKey: String.fromEnvironment('SUPABASE_ANON_KEY'),
    aiProxyUrl: String.fromEnvironment('AI_PROXY_URL'),
  );

  static const none = OnlineConfig();

  final String supabaseUrl;
  final String anonKey;
  final String aiProxyUrl;

  String get _base => supabaseUrl.endsWith('/') ? supabaseUrl.substring(0, supabaseUrl.length - 1) : supabaseUrl;

  Uri api(String path, [Map<String, String>? query]) => Uri.parse('$_base$path').replace(queryParameters: query);

  /// Có máy chủ đồng bộ hay không. Thiếu thì mọi mục trực tuyến bị ẩn.
  bool get hasSupabase => supabaseUrl.startsWith('https://') && anonKey.isNotEmpty;

  /// "Chia nhỏ việc" cần cả máy chủ (để đăng nhập) lẫn địa chỉ proxy.
  bool get hasAi => hasSupabase && aiProxyUrl.startsWith('https://');

  bool get any => hasSupabase;
}
