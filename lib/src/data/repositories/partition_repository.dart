import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/partition.dart';
import '../models/partition_status.dart';
import '../models/room_class.dart';

/// تعريفات الـ Partitions — مرجع النظام الوحيد لعدد الأجهزة.
/// السعر الخاص بالوحدة بالأقروش.
class PartitionRepository {
  PartitionRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  Future<List<Partition>> listAll({bool includeArchived = false}) async {
    final rows = await _db.query(
      'partitions',
      where: includeArchived ? null : 'archived = 0',
      orderBy: 'id ASC',
    );
    return rows.map(Partition.fromMap).toList();
  }

  Future<Partition?> findById(int id) async {
    final rows = await _db.query(
      'partitions',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Partition.fromMap(rows.first);
  }

  Future<int> create({
    required String name,
    String deviceType = 'PS4',
    String? deviceModel,
    int? hourlyRate,
    RoomClass roomClass = RoomClass.standard,
    PartitionStatus status = PartitionStatus.available,
    String? notes,
    DatabaseExecutor? executor,
  }) async {
    final now = DateTime.now().toIso8601String();
    return (executor ?? _db).insert('partitions', <String, Object?>{
      'name': name.trim(),
      'device_type': deviceType,
      'device_model': deviceModel,
      'hourly_rate': hourlyRate,
      'room_class': roomClass.name,
      'status': status.name,
      'notes': notes,
      'archived': 0,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> update(
    int id, {
    String? name,
    String? deviceType,
    String? deviceModel,
    int? hourlyRate,
    bool clearHourlyRate = false,
    RoomClass? roomClass,
    PartitionStatus? status,
    String? notes,
  }) async {
    final values = <String, Object?>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (name != null) {
      values['name'] = name.trim();
    }
    if (deviceType != null) {
      values['device_type'] = deviceType;
    }
    if (deviceModel != null) {
      values['device_model'] = deviceModel;
    }
    if (clearHourlyRate) {
      values['hourly_rate'] = null;
    } else if (hourlyRate != null) {
      values['hourly_rate'] = hourlyRate;
    }
    if (roomClass != null) {
      values['room_class'] = roomClass.name;
    }
    if (status != null) {
      values['status'] = status.name;
    }
    if (notes != null) {
      values['notes'] = notes;
    }
    await _db.update(
      'partitions',
      values,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> setStatus(int id, PartitionStatus status) async {
    await _db.update(
      'partitions',
      <String, Object?>{
        'status': status.name,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> archive(int id) async {
    await _db.update(
      'partitions',
      <String, Object?>{
        'archived': 1,
        'status': PartitionStatus.disabled.name,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// الرقم المقترح للوحدة التالية.
  Future<int> nextPartitionNumber() async {
    final rows = await _db.rawQuery(
      'SELECT MAX(id) AS max_id FROM partitions',
    );
    final maxId = (rows.first['max_id'] as int?) ?? 0;
    return maxId + 1;
  }

  /// هل على الوحدة جلسة نشطة الآن؟
  Future<bool> hasActiveSession(int id) async {
    final rows = await _db.query(
      'sessions',
      columns: <String>['id'],
      where: "partition_id = ? AND status IN ('running','paused')",
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// هل على الوحدة سجل مالي أو جلسات سابقة؟
  Future<bool> hasFinancialHistory(int id) async {
    final sessions = await _db.query(
      'sessions',
      columns: <String>['id'],
      where: 'partition_id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (sessions.isNotEmpty) {
      return true;
    }
    final invoices = await _db.query(
      'invoices',
      columns: <String>['id'],
      where: 'session_id IN (SELECT id FROM sessions WHERE partition_id = ?)',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return invoices.isNotEmpty;
  }
}
