/// Xử lý chữ tiếng Việt: bỏ dấu để tìm kiếm không phân biệt có dấu / không dấu.
library;

const _from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

final Map<int, int> _map = {
  for (var i = 0; i < _from.length; i++) _from.codeUnitAt(i): _to.codeUnitAt(i),
};

/// Chữ thường, bỏ dấu, giữ nguyên độ dài (mỗi ký tự dựng sẵn thành một ký tự).
/// Dấu rời (tổ hợp) được thay bằng khoảng trắng để không lệch vị trí.
String foldVi(String s) {
  final lower = s.toLowerCase();
  final out = StringBuffer();
  for (final c in lower.codeUnits) {
    if (c >= 0x300 && c <= 0x36F) {
      out.writeCharCode(0x200B); // Dấu rời: ký tự rỗng, không ảnh hưởng so khớp chữ.
    } else {
      out.writeCharCode(_map[c] ?? c);
    }
  }
  return out.toString();
}

/// Bỏ dấu rồi bỏ ký tự rỗng: dùng để so khớp.
String normalizeVi(String s) => foldVi(s).replaceAll('​', '');

/// Mọi từ trong [query] đều xuất hiện trong ít nhất một chuỗi của [fields].
/// "hop nhom" khớp "Họp nhóm"; "họp" cũng khớp "hop".
bool matchesQuery(String query, Iterable<String> fields) {
  final words = normalizeVi(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return true;
  final hay = fields.map(normalizeVi).join('\n');
  return words.every(hay.contains);
}
