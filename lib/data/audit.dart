import 'dart:convert';
import 'database.dart';

/// سجل التدقيق: كل فعل مالي أو إداري حساس (بدون أي كلمات مرور أو بيانات سرية).
class Audit {
  static String currentUser = 'system';

  static String _enc(Object? v) => v == null ? '' : (v is String ? v : jsonEncode(v));

  static Future<void> log(String action, {String? entity, Object? before, Object? after}) async {
    try {
      await AppDb.db.insert('audit_log', {
        'ts': DateTime.now().millisecondsSinceEpoch,
        'username': currentUser,
        'action': action,
        'entity': entity,
        'before': _enc(before),
        'after': _enc(after),
      });
    } catch (e) {
      Diag.error('audit', 'فشل كتابة سجل التدقيق: $e');
    }
  }
}

/// سجل التشخيص الداخلي — لا يُكتب فيه أي كلمة مرور.
class Diag {
  static Future<void> _w(String level, String area, String msg) async {
    try {
      await AppDb.db.insert('diag_log', {
        'ts': DateTime.now().millisecondsSinceEpoch,
        'level': level,
        'area': area,
        'message': msg,
      });
    } catch (_) {}
  }

  static Future<void> info(String area, String msg) => _w('info', area, msg);
  static Future<void> warn(String area, String msg) => _w('warn', area, msg);
  static Future<void> error(String area, String msg) => _w('error', area, msg);
}
