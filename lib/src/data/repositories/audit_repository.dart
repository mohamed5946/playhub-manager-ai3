import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/audit_entry.dart';

/// سجل التدقيق — كل عملية إدارية أو حساسة.
/// لا توجد هنا أي عملية تعديل أو حذف: السجل إلحاقي فقط (مقيد بمشغّلات
/// في قاعدة البيانات منذ v4).
class AuditRepository {
  AuditRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  Future<void> log({
    required String action,
    required String actor,
    int? actorUserId,
    String? entityType,
    int? entityId,
    String? details,
    Map<String, Object?>? beforeJson,
    Map<String, Object?>? afterJson,
    DatabaseExecutor? executor,
  }) async {
    await (executor ?? _db).insert('audit_log', <String, Object?>{
      'action': action,
      'entity_type': entityType,
      'entity_id': entityId,
      'actor': actor,
      'actor_user_id': actorUserId,
      'details': details,
      'before_json': beforeJson == null ? null : jsonEncode(beforeJson),
      'after_json': afterJson == null ? null : jsonEncode(afterJson),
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

  /// صفوف فاعلين معيّنين في فترة زمنية — مصدر قائمة مراجعة النشاط.
  /// actorUserIds = null تعني كل الصفوف بما فيها النظامية والقديمة؛
  /// قائمة فارغة تعني بلا صفوف. from شاملة، to حصرية، بالتوقيت المحلي.
  Future<List<AuditEntry>> queryByActorAndPeriod({
    List<int>? actorUserIds,
    required DateTime from,
    required DateTime to,
    int limit = 100,
    int offset = 0,
  }) async {
    final where = <String>['created_at >= ?', 'created_at < ?'];
    final args = <Object?>[
      from.toIso8601String(),
      to.toIso8601String(),
    ];
    if (actorUserIds != null) {
      if (actorUserIds.isEmpty) {
        return const <AuditEntry>[];
      }
      final placeholders =
          List<String>.filled(actorUserIds.length, '?').join(', ');
      where.add('actor_user_id IN ($placeholders)');
      args.addAll(actorUserIds);
    }
    final rows = await _db.query(
      'audit_log',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'id DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(AuditEntry.fromMap).toList();
  }

  Future<int> countByActorAndPeriod({
    List<int>? actorUserIds,
    required DateTime from,
    required DateTime to,
  }) async {
    final where = <String>['created_at >= ?', 'created_at < ?'];
    final args = <Object?>[
      from.toIso8601String(),
      to.toIso8601String(),
    ];
    if (actorUserIds != null) {
      if (actorUserIds.isEmpty) {
        return 0;
      }
      final placeholders =
          List<String>.filled(actorUserIds.length, '?').join(', ');
      where.add('actor_user_id IN ($placeholders)');
      args.addAll(actorUserIds);
    }
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM audit_log WHERE ${where.join(' AND ')}',
      args,
    );
    return (rows.first['c'] as num?)?.toInt() ?? 0;
  }
}
