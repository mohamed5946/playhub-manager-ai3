import 'dart:io';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../core/format.dart';
import '../data/settings.dart';

class ExportService {
  static Future<Directory> _dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory(p.join(docs.path, 'PlayHub', 'Exports'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static String _stamp() => DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());

  static String _csvCell(Object? v) {
    final s = (v ?? '').toString().replaceAll('"', '""');
    return '"$s"';
  }

  /// CSV بترميز UTF-8 مع BOM ليفتح العربي سليمًا في Excel.
  static Future<String> csv(String name, List<String> headers, List<List<Object?>> rows) async {
    final f = File(p.join((await _dir()).path, '${name}_${_stamp()}.csv'));
    final b = StringBuffer('﻿');
    b.writeln(headers.map(_csvCell).join(','));
    for (final r in rows) {
      b.writeln(r.map(_csvCell).join(','));
    }
    await f.writeAsString(b.toString());
    return f.path;
  }

  /// "PDF": صفحة HTML مصمّمة للطباعة (RTL) تُفتح في المتصفح، ومنها "طباعة ← حفظ كـ PDF".
  /// هذا يضمن تشكيل الحروف العربية بشكل صحيح دون الاعتماد على خطوط مضمنة.
  static Future<String> printable(String title, List<String> headers, List<List<Object?>> rows,
      {String? subtitle}) async {
    String esc(Object? v) => (v ?? '')
        .toString()
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
    final b = StringBuffer('''<!doctype html><html dir="rtl" lang="ar"><head><meta charset="utf-8">
<title>${esc(title)}</title>
<style>
 body{font-family:'Segoe UI',Tahoma,sans-serif;margin:32px;color:#0b1534}
 h1{margin:0 0 4px;font-size:26px} .sub{color:#5b6b8f;margin-bottom:22px}
 table{width:100%;border-collapse:collapse;font-size:14px}
 th{background:#0b1534;color:#fff;padding:10px 12px;text-align:right}
 td{padding:9px 12px;border-bottom:1px solid #e3e8f4} tr:nth-child(even) td{background:#f6f8fd}
 .foot{margin-top:24px;color:#8a97b5;font-size:12px}
 @media print{body{margin:12mm}}
</style></head><body>
<h1>${esc(title)}</h1><div class="sub">${esc(Settings.get('shop_name'))} — ${esc(subtitle ?? fmtDateTime(DateTime.now().millisecondsSinceEpoch))}</div>
<table><thead><tr>${headers.map((h) => '<th>${esc(h)}</th>').join()}</tr></thead><tbody>''');
    for (final r in rows) {
      b.write('<tr>${r.map((c) => '<td>${esc(c)}</td>').join()}</tr>');
    }
    b.write('</tbody></table><div class="foot">PlayHub Manager</div></body></html>');
    final f = File(p.join((await _dir()).path, '${title.replaceAll(' ', '_')}_${_stamp()}.html'));
    await f.writeAsString(b.toString());
    return f.path;
  }

  /// فتح ملف بالبرنامج الافتراضي في Windows.
  static Future<void> open(String path) async {
    try {
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', path]);
      }
    } catch (_) {}
  }
}
