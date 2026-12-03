import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/order_item.dart';
import '../models/product.dart';

/// أصناف الطلبات المضافة إلى فاتورة الجلسة — كل المبالغ بالأقروش.
class OrderRepository {
  OrderRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  /// كل سطور الجلسة بما فيها المحذوفة ناعمًا — تبقى في السجل.
  Future<List<OrderItem>> listForSession(int sessionId) async {
    final rows = await _db.query(
      'order_items',
      where: 'session_id = ?',
      whereArgs: <Object?>[sessionId],
      orderBy: 'id ASC',
    );
    return rows.map(OrderItem.fromMap).toList();
  }

  /// السطور المحسوبة فعليًا — المحذوفة منها مستبعدة.
  Future<List<OrderItem>> listActiveForSession(int sessionId) async {
    final rows = await _db.query(
      'order_items',
      where: 'session_id = ? AND is_removed = 0',
      whereArgs: <Object?>[sessionId],
      orderBy: 'id ASC',
    );
    return rows.map(OrderItem.fromMap).toList();
  }

  /// إضافة صنف إلى جلسة — يندمج مع السطر النشط لنفس المنتج بدل تكراره
  /// (W-08): ثلاث نقرات على "بيبسي" تصنع سطرًا واحدًا ×3 لا ثلاثة سطور.
  ///
  /// يرفض الإضافة لو لم تكن الجلسة جارية/موقوفة أو لو كان المنتج غير نشط
  /// (W-09): لا بيع في جلسة منتهية أو مُفوتَرة أبدًا.
  Future<int> addItem({
    required int sessionId,
    required Product product,
    int quantity = 1,
    required int addedByUserId,
    DatabaseExecutor? executor,
  }) async {
    final safeQuantity = quantity < 1 ? 1 : quantity;
    // معاملة خارجية جاهزة تُستخدم كما هي؛ وبدونها تُفتح معاملة جديدة.
    // (DatabaseExecutor بلا transaction — الخطأ السابق كان هنا.)
    Future<int> run(DatabaseExecutor db) async {
      final sessionRows = await db.query(
        'sessions',
        columns: <String>['status'],
        where: 'id = ?',
        whereArgs: <Object?>[sessionId],
        limit: 1,
      );
      if (sessionRows.isEmpty) {
        throw StateError('الجلسة غير موجودة');
      }
      final status = sessionRows.first['status'] as String?;
      if (status != 'running' && status != 'paused') {
        throw StateError('لا يمكن إضافة أصناف إلى جلسة منتهية');
      }
      if (!product.isActive || product.isRemoved) {
        throw StateError('المنتج غير متاح للبيع');
      }

      final existing = await db.query(
        'order_items',
        where: 'session_id = ? AND product_id = ? AND is_removed = 0',
        whereArgs: <Object?>[sessionId, product.id],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        final item = OrderItem.fromMap(existing.first);
        final nextQuantity = item.quantity + safeQuantity;
        await db.update(
          'order_items',
          <String, Object?>{
            'quantity': nextQuantity,
            'line_total': item.unitPrice * nextQuantity,
          },
          where: 'id = ?',
          whereArgs: <Object?>[item.id],
        );
        return item.id;
      }

      final lineTotal = product.salePrice * safeQuantity;
      return db.insert('order_items', <String, Object?>{
        'session_id': sessionId,
        'product_id': product.id,
        'product_name': product.name,
        'category': product.category.name,
        'unit_price': product.salePrice,
        'quantity': safeQuantity,
        'line_total': lineTotal,
        'is_removed': 0,
        'added_by_user_id': addedByUserId,
        'created_at': DateTime.now().toIso8601String(),
      });
    }

    final given = executor;
    if (given != null) {
      return run(given);
    }
    return _db.transaction((Transaction txn) => run(txn));
  }

  Future<void> updateQuantity(
    int itemId,
    int quantity, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? _db;
    final rows = await db.query(
      'order_items',
      where: 'id = ?',
      whereArgs: <Object?>[itemId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return;
    }
    final item = OrderItem.fromMap(rows.first);
    final safeQuantity = quantity < 1 ? 1 : quantity;
    await db.update(
      'order_items',
      <String, Object?>{
        'quantity': safeQuantity,
        'line_total': item.unitPrice * safeQuantity,
      },
      where: 'id = ?',
      whereArgs: <Object?>[itemId],
    );
  }

  /// حذف ناعم لسطر طلب: يختفي من الإجماليات والفاتورة ويبقى في السجل.
  Future<void> softRemove(
    int itemId, {
    required String reason,
    required int removedByUserId,
    DatabaseExecutor? executor,
  }) async {
    await (executor ?? _db).update(
      'order_items',
      <String, Object?>{
        'is_removed': 1,
        'removed_reason': reason,
        'removed_by_user_id': removedByUserId,
      },
      where: 'id = ?',
      whereArgs: <Object?>[itemId],
    );
  }

  /// إجمالي الطلبات لكل جلسة نشطة — السطور المحذوفة مستبعدة.
  Future<Map<int, int>> totalsForSessions(List<int> sessionIds) async {
    if (sessionIds.isEmpty) {
      return <int, int>{};
    }
    final placeholders = List<String>.filled(sessionIds.length, '?').join(', ');
    final rows = await _db.rawQuery(
      'SELECT session_id, COALESCE(SUM(line_total), 0) AS total FROM order_items '
      'WHERE is_removed = 0 AND session_id IN ($placeholders) GROUP BY session_id',
      sessionIds,
    );
    return <int, int>{
      for (final row in rows)
        row['session_id'] as int: (row['total'] as num?)?.toInt() ?? 0,
    };
  }

  /// إجمالي الطلبات على الجلسة — السطور المحذوفة مستبعدة.
  Future<int> extrasTotal(int sessionId) async {
    final rows = await _db.rawQuery(
      'SELECT COALESCE(SUM(line_total), 0) AS total FROM order_items '
      'WHERE session_id = ? AND is_removed = 0',
      <Object?>[sessionId],
    );
    return (rows.first['total'] as num?)?.toInt() ?? 0;
  }
}
