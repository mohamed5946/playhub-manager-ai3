import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/audit_entry.dart';

/// سجل التدقيق — كل عملية إدارية أو حساسة.
class AuditRepository {
  AuditRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  Future<void> log({
    required String action,
    required String actor,
    String? entityType,
    int? entityId,
    String? details,
  }) async {
    await _db.insert('audit_log', <String, Object?>{
      'action': action,
      'entity_type': entityType,
      'entity_id': entityId,
      'actor': actor,
      'details': details,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<AuditEntry>> recent(
      {int limit = 200, String? actionFilter}) async {
    final rows = await _db.query(
      'audit_log',
      where: actionFilter == null ? null : 'action = ?',
      whereArgs: actionFilter == null ? null : <Object?>[actionFilter],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(AuditEntry.fromMap).toList();
  }
}
