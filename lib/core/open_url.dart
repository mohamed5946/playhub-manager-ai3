import 'dart:io';
import '../data/audit.dart';

/// فتح رابط في متصفح النظام (Windows/Linux) — بدون اعتماديات إضافية.
Future<void> openUrl(String url) async {
  if (url.isEmpty) return;
  try {
    if (Platform.isWindows) {
      await Process.run('cmd', ['/c', 'start', '', url]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [url]);
    }
  } catch (e) {
    Diag.error('open-url', '$e');
    rethrow;
  }
}
