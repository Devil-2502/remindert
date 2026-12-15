import 'auth.dart';
import 'config.dart';
import 'http.dart';

class StepDraft {
  StepDraft(this.title, this.minutes);
  String title;
  int minutes;
}

/// "Chia nhỏ" bằng AI qua proxy trên máy chủ (không có khóa nào trong app).
/// Chỉ gửi tên việc, và ghi chú nếu người dùng đồng ý.
class AiBreakdown {
  AiBreakdown(this.config, this.auth, {JsonHttp? http}) : http = http ?? auth.http;
  final OnlineConfig config;
  final OnlineAuth auth;
  final JsonHttp http;

  Future<List<StepDraft>> split(String title, {String notes = ''}) async {
    final r = await http.send(
      'POST',
      Uri.parse(config.aiProxyUrl),
      headers: await auth.authHeaders(),
      body: {'title': title, if (notes.trim().isNotEmpty) 'notes': notes},
    );
    final j = r.orThrow();
    final list = (j is Map ? j['subtasks'] : null) as List? ?? const [];
    return [
      for (final s in list)
        if (s is Map && '${s['title'] ?? ''}'.trim().isNotEmpty)
          StepDraft('${s['title']}'.trim(), (s['minutes'] as num?)?.toInt() ?? 0),
    ];
  }
}
