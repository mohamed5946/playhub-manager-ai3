import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/customer.dart';

/// يوحّد كتابة الجوال قبل الحفظ والمطابقة: أرقام مشرقية ← غربية،
/// وتُحذف المسافات والشرطات حتى يطابق «0100 123» نفس «0100123».
String normalizeCustomerMobile(String mobile) {
  const eastern = <String, String>{
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
    '۰': '0',
    '۱': '1',
    '۲': '2',
    '۳': '3',
    '۴': '4',
    '۵': '5',
    '۶': '6',
    '۷': '7',
    '۸': '8',
    '۹': '9',
  };
  var cleaned = mobile.trim();
  eastern.forEach((key, value) {
    cleaned = cleaned.replaceAll(key, value);
  });
  return cleaned.replaceAll(' ', '').replaceAll('-', '');
}

/// عملاء برنامج الولاء — مطابقة بالجوال، وعدّ الزيارات، وتراكم الخصومات.
class CustomerRepository {
  CustomerRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  Future<Customer?> findByMobile(String mobile, {DatabaseExecutor? executor}) async {
    final db = executor ?? _db;
    final normalized = normalizeCustomerMobile(mobile);
    if (normalized.isEmpty) {
      return null;
    }
    final rows = await db.query(
      'customers',
      where: 'mobile = ?',
      whereArgs: <Object?>[normalized],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Customer.fromMap(rows.first);
  }

  /// يسجّل زيارة لعميل عند بدء جلسة بجواله: عميل جديد يُنشأ
  /// بزيارة واحدة، والعميل العائد تزيد زياراته واحدة.
  ///
  /// الاسم المكتوب يُحفظ للعميل الجديد، ويحدّث اسم العائد فقط
  /// لو كُتب اسم غير فارغ — الاسم الفارغ لا يمسح الاسم المحفوظ.
  Future<Customer> recordVisit({
    required String mobile,
    String? name,
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? _db;
    final normalized = normalizeCustomerMobile(mobile);
    if (normalized.isEmpty) {
      throw StateError('جوال العميل فارغ');
    }
    final now = DateTime.now().toIso8601String();
    final existing = await findByMobile(normalized, executor: db);
    if (existing == null) {
      final id = await db.insert('customers', <String, Object?>{
        'name': (name ?? '').trim(),
        'mobile': normalized,
        'visits': 1,
        'total_discount_piasters': 0,
        'created_at': now,
        'updated_at': now,
      });
      final rows = await db.query(
        'customers',
        where: 'id = ?',
        whereArgs: <Object?>[id],
        limit: 1,
      );
      return Customer.fromMap(rows.first);
    }
    final trimmedName = (name ?? '').trim();
    await db.update(
      'customers',
      <String, Object?>{
        if (trimmedName.isNotEmpty) 'name': trimmedName,
        'visits': existing.visits + 1,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: <Object?>[existing.id],
    );
    final rows = await db.query(
      'customers',
      where: 'id = ?',
      whereArgs: <Object?>[existing.id],
      limit: 1,
    );
    return Customer.fromMap(rows.first);
  }

  /// يضيف خصم ولاء من فاتورة إلى إجمالي خصومات العميل.
  Future<void> addDiscount({
    required String mobile,
    required int amountPiasters,
    DatabaseExecutor? executor,
  }) async {
    if (amountPiasters <= 0) {
      return;
    }
    final db = executor ?? _db;
    final normalized = normalizeCustomerMobile(mobile);
    if (normalized.isEmpty) {
      return;
    }
    await db.rawUpdate(
      'UPDATE customers SET total_discount_piasters = '
      'total_discount_piasters + ?, updated_at = ? WHERE mobile = ?',
      <Object?>[
        amountPiasters,
        DateTime.now().toIso8601String(),
        normalized,
      ],
    );
  }

  /// كل العملاء — الأكثر زيارة أولًا.
  Future<List<Customer>> listAll() async {
    final rows = await _db.query(
      'customers',
      orderBy: 'visits DESC, updated_at DESC',
    );
    return rows.map(Customer.fromMap).toList();
  }
}
