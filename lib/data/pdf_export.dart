import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';

/// 5.4: phạm vi xuất (PDF / .ics).
enum ExportRange { today, week, open }

const exportRangeLabels = {
  ExportRange.today: 'Hôm nay',
  ExportRange.week: '7 ngày tới',
  ExportRange.open: 'Mọi việc chưa xong',
};

/// Chọn việc theo phạm vi. "Hôm nay" và "7 ngày tới" gồm cả việc quá hạn chưa xong.
List<Task> tasksInRange(Iterable<Task> tasks, ExportRange r, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final end = switch (r) {
    ExportRange.today => today.add(const Duration(days: 1)),
    ExportRange.week => today.add(const Duration(days: 7)),
    ExportRange.open => null,
  };
  final out = [
    for (final t in tasks)
      if (t.deletedAt == null && !t.done)
        if (end == null || (t.dueAt != null && t.dueAt!.isBefore(end))) t,
  ];
  out.sort((a, b) {
    final x = a.dueAt, y = b.dueAt;
    if (x == null && y == null) return a.title.compareTo(b.title);
    if (x == null) return 1;
    if (y == null) return -1;
    return x.compareTo(y);
  });
  return out;
}

String _two(int n) => n.toString().padLeft(2, '0');
String _dayTitle(DateTime d, DateTime now) {
  final day = DateTime(d.year, d.month, d.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = day.difference(today).inDays;
  final name = diff == 0 ? 'Hôm nay' : diff == 1 ? 'Ngày mai' : diff < 0 ? 'Quá hạn' : _cap(weekdayLong[d.weekday - 1]);
  return diff < 0 ? name : '$name, ${_two(d.day)}/${_two(d.month)}';
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Nhóm việc theo ngày (việc quá hạn gộp một nhóm, việc không giờ cuối cùng).
List<(String, List<Task>)> groupForPrint(List<Task> tasks, DateTime now) {
  final groups = <String, List<Task>>{};
  for (final t in tasks) {
    final key = t.dueAt == null ? 'Không có giờ' : _dayTitle(t.dueAt!, now);
    (groups[key] ??= []).add(t);
  }
  return [for (final e in groups.entries) (e.key, e.value)];
}

/// Tệp PDF kế hoạch: tiêu đề, nhóm theo ngày, ô tích, giờ, nhãn, checklist.
Future<Uint8List> buildPlanPdf({
  required List<Task> tasks,
  required String rangeLabel,
  required DateTime now,
  required pw.Font regular,
  required pw.Font bold,
  Map<int, List<Subtask>> subtasks = const {},
}) async {
  final doc = pw.Document(title: 'ReminderT - $rangeLabel', creator: 'ReminderT');
  final theme = pw.ThemeData.withFont(base: regular, bold: bold);
  const ink = PdfColor.fromInt(0xFF1F2430);
  const subtle = PdfColor.fromInt(0xFF6B7280);
  const line = PdfColor.fromInt(0xFFDADDE3);
  const high = PdfColor.fromInt(0xFFD64545);

  pw.Widget box(bool done) => pw.Container(
        width: 11,
        height: 11,
        margin: const pw.EdgeInsets.only(top: 2, right: 8),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: subtle, width: 1), borderRadius: pw.BorderRadius.circular(2)),
        child: done ? pw.Center(child: pw.Text('x', style: const pw.TextStyle(fontSize: 8, color: ink))) : null,
      );

  pw.Widget taskRow(Task t) {
    final subs = subtasks[t.id] ?? const <Subtask>[];
    final meta = [
      if (t.dueAt != null) t.durationMin > 0 ? '${_two(t.startAt!.hour)}:${_two(t.startAt!.minute)}–${_two(t.dueAt!.hour)}:${_two(t.dueAt!.minute)}' : '${_two(t.dueAt!.hour)}:${_two(t.dueAt!.minute)}',
      if (t.tag.isNotEmpty) '#${t.tag}',
      if (t.rule.repeats) 'lặp lại',
    ].join('  ·  ');
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 6),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: line, width: .5))),
      child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        box(false),
        pw.Expanded(
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Row(children: [
              if (t.priority == Priority.high)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(right: 4),
                  child: pw.Text('!', style: pw.TextStyle(color: high, fontWeight: pw.FontWeight.bold)),
                ),
              pw.Expanded(child: pw.Text(t.title, style: const pw.TextStyle(fontSize: 11.5, color: ink))),
            ]),
            if (meta.isNotEmpty) pw.Text(meta, style: const pw.TextStyle(fontSize: 9, color: subtle)),
            if (t.description.isNotEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 2),
                child: pw.Text(t.description, style: const pw.TextStyle(fontSize: 9.5, color: subtle)),
              ),
            for (final s in subs)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 3, left: 2),
                child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  box(s.done),
                  pw.Expanded(child: pw.Text(s.title, style: const pw.TextStyle(fontSize: 10, color: ink))),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }

  final groups = groupForPrint(tasks, now);
  doc.addPage(pw.MultiPage(
    theme: theme,
    pageFormat: PdfPageFormat.a4.copyWith(marginLeft: 40, marginRight: 40, marginTop: 40, marginBottom: 40),
    header: (ctx) => ctx.pageNumber == 1
        ? pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Kế hoạch: $rangeLabel', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: ink)),
            pw.SizedBox(height: 2),
            pw.Text('In từ ReminderT lúc ${_two(now.hour)}:${_two(now.minute)} ngày ${_two(now.day)}/${_two(now.month)}/${now.year} · ${tasks.length} việc',
                style: const pw.TextStyle(fontSize: 9, color: subtle)),
            pw.SizedBox(height: 14),
          ])
        : pw.SizedBox(),
    footer: (ctx) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('Trang ${ctx.pageNumber}/${ctx.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: subtle)),
    ),
    build: (ctx) => [
      if (tasks.isEmpty) pw.Text('Không có việc nào trong phạm vi này.', style: const pw.TextStyle(color: subtle)),
      for (final (title, list) in groups) ...[
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 10, bottom: 2),
          child: pw.Text(title, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: ink)),
        ),
        for (final t in list) taskRow(t),
      ],
    ],
  ));
  return doc.save();
}
