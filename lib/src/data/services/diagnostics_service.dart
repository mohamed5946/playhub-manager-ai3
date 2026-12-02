import 'dart:async';

import '../db/app_database.dart';
import '../models/diagnostics_entry.dart';

/// سجل تشخيص داخلي — سبب كل فشل بدقّة، بلا كلمات مرور أو بيانات حساسة.
class DiagnosticsService {
  DiagnosticsService();

  AppDatabase? _database;

  final List<DiagnosticsEntry> _pending = <DiagnosticsEntry>[];

  /// الربط بقاعدة البيانات بعد فتحها.
  void attach(AppDatabase database) {
    _database = database;
    final queued = List<DiagnosticsEntry>.from(_pending);
    _pending.clear();
    for (final entry in queued) {
      unawaited(_write(entry));
    }
  }

  /// تسجيل حدث تشخيصي.
  Future<void> log({
    required DiagnosticsLevel level,
    required String category,
    required String message,
    String? details,
  }) async {
    final entry = DiagnosticsEntry(
      id: 0,
      level: level,
      category: category,
      message: message,
      details: redact(details),
      createdAt: DateTime.now(),
    );
    final database = _database;
    if (database == null || !database.isOpen) {
      _pending.add(entry);
      if (_pending.length > 200) {
        _pending.removeAt(0);
      }
      return;
    }
    await _write(entry);
  }

  Future<void> _write(DiagnosticsEntry entry) async {
    final database = _database;
    if (database == null || !database.isOpen) {
      return;
    }
    try {
      await database.database.insert(
        'diagnostics_log',
        entry.toMap()..remove('id'),
      );
    } catch (_) {
      // السجل التشخيصي لا يجب أن يُسقط البرنامج عند أي خلل.
    }
  }

  /// أحدث المدخلات لعرضها داخل البرنامج.
  Future<List<DiagnosticsEntry>> recent({int limit = 200}) async {
    final database = _database;
    if (database == null || !database.isOpen) {
      return List<DiagnosticsEntry>.from(_pending.reversed);
    }
    final rows = await database.database.query(
      'diagnostics_log',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(DiagnosticsEntry.fromMap).toList();
  }

  Future<int> clear() async {
    final database = _database;
    if (database == null || !database.isOpen) {
      return 0;
    }
    return database.database.delete('diagnostics_log');
  }

  /// إخفاء أي بيانات حساسة قبل التخزين.
  static String redact(String? text) {
    if (text == null || text.isEmpty) {
      return '';
    }
    return text.replaceAll(
      RegExp(
        r'(password|passwd|pwd|hash|secret|token|pin)\s*[:=]\s*\S+',
        caseSensitive: false,
      ),
      r'$1=[محجوب]',
    );
  }
}
