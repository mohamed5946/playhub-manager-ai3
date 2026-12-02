import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/invoice.dart';

/// الفواتير المكتملة — لا تُحذف. المبالغ كلها بالأقروش.
class InvoiceRepository {
  InvoiceRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  Future<Invoice?> findBySession(int sessionId) async {
    final rows = await _db.query(
      'invoices',
      where: 'session_id = ?',
      whereArgs: <Object?>[sessionId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Invoice.fromMap(rows.first);
  }

  Future<Invoice?> findById(int id) async {
    final rows = await _db.query(
      'invoices',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Invoice.fromMap(rows.first);
  }

  Future<List<Invoice>> listRecent({int limit = 100}) async {
    final rows = await _db.query(
      'invoices',
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.map(Invoice.fromMap).toList();
  }

  /// إيراد يوم محدد بالأقروش.
  Future<int> revenueForDay(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    final rows = await _db.rawQuery(
      'SELECT COALESCE(SUM(total_amount), 0) AS total FROM invoices WHERE created_at >= ? AND created_at < ?',
      <Object?>[start.toIso8601String(), end.toIso8601String()],
    );
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  /// إيراد فترة محددة بالأقروش.
  Future<int> revenueBetween(DateTime from, DateTime to) async {
    final rows = await _db.rawQuery(
      'SELECT COALESCE(SUM(total_amount), 0) AS total FROM invoices WHERE created_at >= ? AND created_at <= ?',
      <Object?>[from.toIso8601String(), to.toIso8601String()],
    );
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }

  /// رقم الفاتورة التالي.
  Future<String> nextInvoiceNumber(String prefix) async {
    final rows = await _db.rawQuery(
      'SELECT COALESCE(MAX(id), 0) AS max_id FROM invoices',
    );
    final next = ((rows.first['max_id'] as num?)?.toInt() ?? 0) + 1;
    return '$prefix-${next.toString().padLeft(5, '0')}';
  }
}
