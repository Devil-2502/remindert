/// Nhật ký lỗi trong máy (5.5).
///
/// * Lỗi Flutter (vẽ màn hình), lỗi bất đồng bộ không ai bắt, và lỗi làm
///   app Android bị đóng (ReminderTApp.kt) đều được ghi vào thư mục riêng của
///   app: `<databases>/crash/dart.jsonl` và `<databases>/crash/android.jsonl`, mỗi dòng
///   một JSON `{"at","src","msg","stack","ver"}`.
/// * Không có gì tự gửi đi. Lần mở sau app báo nhẹ, người dùng tự bấm "Gửi báo
///   lỗi" (bảng Chia sẻ của máy: email, Zalo…) nếu muốn. Nhờ vậy app không thu
///   thập dữ liệu nào (mục An toàn dữ liệu trên CH Play).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import '../version.dart';

class CrashEntry {
  final DateTime at;

  /// 'flutter' (lỗi vẽ màn hình), 'async' (lỗi không bắt), 'android' (app bị đóng).
  final String source;
  final String message;
  final String stack;
  final String version;
  const CrashEntry({required this.at, required this.source, required this.message, this.stack = '', this.version = ''});

  bool get fatal => source == 'android';

  Map<String, Object> toJson() =>
      {'at': at.toIso8601String(), 'src': source, 'msg': message, 'stack': stack, 'ver': version};

  static CrashEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    if (at == null) return null;
    return CrashEntry(
      at: at,
      source: '${j['src'] ?? 'async'}',
      message: '${j['msg'] ?? ''}',
      stack: '${j['stack'] ?? ''}',
      version: '${j['ver'] ?? ''}',
    );
  }

  String get title {
    final first = message.split('\n').first.trim();
    return first.length > 140 ? '${first.substring(0, 140)}…' : first;
  }

  String get sourceLabel => switch (source) {
        'android' => 'App bị đóng đột ngột',
        'flutter' => 'Lỗi hiển thị',
        _ => 'Lỗi trong lúc chạy',
      };
}

class CrashLog {
  CrashLog({this.maxBytes = 200 * 1024, this.keep = 30});

  static final instance = CrashLog();

  final int maxBytes;
  final int keep;
  Directory? _dir;
  String? _lastMsg;
  DateTime? _lastAt;

  /// Thư mục ghi (đặt sẵn khi kiểm thử).
  set directory(Directory d) => _dir = d;

  Future<void> init() async {
    if (_dir != null) return;
    try {
      _dir = Directory('${await getDatabasesPath()}/crash');
    } catch (_) {}
  }

  File? get _dartFile => _dir == null ? null : File('${_dir!.path}/dart.jsonl');
  File? get _androidFile => _dir == null ? null : File('${_dir!.path}/android.jsonl');

  /// Ghi một lỗi. Không bao giờ ném lỗi ra ngoài. Lỗi y hệt lặp lại trong 10
  /// giây (ví dụ cùng một khung vẽ hỏng) chỉ ghi một lần.
  void record(Object error, StackTrace? stack, {String source = 'async', DateTime? at}) {
    try {
      final now = at ?? DateTime.now();
      final msg = '$error';
      if (msg == _lastMsg && _lastAt != null && now.difference(_lastAt!).inSeconds.abs() < 10) return;
      _lastMsg = msg;
      _lastAt = now;
      final f = _dartFile;
      if (f == null) return;
      f.parent.createSync(recursive: true);
      final st = (stack?.toString() ?? '').split('\n').take(40).join('\n');
      final e = CrashEntry(at: now, source: source, message: msg, stack: st, version: '$appVersion+$appBuild');
      f.writeAsStringSync('${jsonEncode(e.toJson())}\n', mode: FileMode.append, flush: true);
      if (f.lengthSync() > maxBytes) _trim(f);
    } catch (_) {}
  }

  void recordFlutter(FlutterErrorDetails d) =>
      record(d.exceptionAsString(), d.stack, source: 'flutter');

  void _trim(File f) {
    final lines = f.readAsLinesSync().where((l) => l.trim().isNotEmpty).toList();
    final kept = lines.length > keep ? lines.sublist(lines.length - keep) : lines;
    f.writeAsStringSync('${kept.join('\n')}\n', flush: true);
  }

  /// Mọi lỗi đã ghi, mới nhất trước.
  Future<List<CrashEntry>> read() async {
    final out = <CrashEntry>[];
    for (final f in [_dartFile, _androidFile]) {
      if (f == null || !await f.exists()) continue;
      try {
        for (final line in await f.readAsLines()) {
          if (line.trim().isEmpty) continue;
          try {
            final e = CrashEntry.fromJson(jsonDecode(line));
            if (e != null) out.add(e);
          } catch (_) {}
        }
      } catch (_) {}
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  Future<void> clear() async {
    for (final f in [_dartFile, _androidFile]) {
      try {
        if (f != null && await f.exists()) await f.delete();
      } catch (_) {}
    }
    _lastMsg = null;
  }

  /// Nội dung báo lỗi để người dùng gửi đi (không có dữ liệu việc / ghi chú).
  static String report(List<CrashEntry> entries, {String device = ''}) {
    final b = StringBuffer()
      ..writeln('Báo lỗi ReminderT $appVersion (build $appBuild)')
      ..writeln(device.isEmpty ? '' : 'Máy: $device')
      ..writeln('Số lỗi: ${entries.length}')
      ..writeln();
    for (final e in entries.take(15)) {
      b
        ..writeln('--- ${e.at.toIso8601String()} · ${e.source} · ${e.version}')
        ..writeln(e.message.trim());
      if (e.stack.trim().isNotEmpty) b.writeln(e.stack.trim());
      b.writeln();
    }
    return b.toString();
  }
}
