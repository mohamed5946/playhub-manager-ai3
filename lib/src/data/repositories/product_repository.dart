import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/product.dart';
import '../models/product_category.dart';

/// كتالوج المنتجات والأسعار — يكتبه الأدمن وحده ويقرأه الموظف للبيع.
/// الأسعار كلها بالأقروش.
class ProductRepository {
  ProductRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  /// كل المنتجات — بما فيها المحذوفة ناعمًا (الأدمن يحتاجها للسجل).
  Future<List<Product>> listAll() async {
    final rows = await _db.query(
      'products',
      orderBy: 'category ASC, name ASC',
    );
    return rows.map(Product.fromMap).toList();
  }

  /// الأصناف المتاحة للبيع: نشطة وغير محذوفة.
  Future<List<Product>> listActive() async {
    final rows = await _db.query(
      'products',
      where: 'is_active = 1 AND is_removed = 0',
      orderBy: 'category ASC, name ASC',
    );
    return rows.map(Product.fromMap).toList();
  }

  /// الأصناف المحذوفة ناعمًا — تبقى في السجل مع سبب الحذف.
  Future<List<Product>> listRemoved() async {
    final rows = await _db.query(
      'products',
      where: 'is_removed = 1',
      orderBy: 'removed_at DESC, name ASC',
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> findById(int id) async {
    final rows = await _db.query(
      'products',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Product.fromMap(rows.first);
  }

  Future<int> create({
    required String name,
    required ProductCategory category,
    required int salePrice,
    int? purchasePrice,
    bool isActive = true,
  }) async {
    final now = DateTime.now().toIso8601String();
    return _db.insert('products', <String, Object?>{
      'name': name.trim(),
      'category': category.name,
      'sale_price': salePrice,
      'purchase_price': purchasePrice,
      'is_active': isActive ? 1 : 0,
      'is_removed': 0,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> update(
    int id, {
    String? name,
    ProductCategory? category,
    int? salePrice,
    int? purchasePrice,
    bool clearPurchasePrice = false,
    bool? isActive,
  }) async {
    final values = <String, Object?>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (name != null) {
      values['name'] = name.trim();
    }
    if (category != null) {
      values['category'] = category.name;
    }
    if (salePrice != null) {
      values['sale_price'] = salePrice;
    }
    if (clearPurchasePrice) {
      values['purchase_price'] = null;
    } else if (purchasePrice != null) {
      values['purchase_price'] = purchasePrice;
    }
    if (isActive != null) {
      values['is_active'] = isActive ? 1 : 0;
    }
    await _db.update(
      'products',
      values,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> setActive(int id, bool isActive) async {
    await _db.update(
      'products',
      <String, Object?>{
        'is_active': isActive ? 1 : 0,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// هل الصنف مرتبط بمبيعات سابقة؟ عندها يبقى في السجل ولا يُمسح.
  Future<bool> hasSales(int id) async {
    final rows = await _db.query(
      'order_items',
      columns: <String>['id'],
      where: 'product_id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// حذف ناعم: الصنف يختفي من البيع ويبقى في السجل مع سبب الحذف وتاريخه.
  Future<void> softDelete(
    int id, {
    required String reason,
    required String removedBy,
  }) async {
    final now = DateTime.now().toIso8601String();
    await _db.update(
      'products',
      <String, Object?>{
        'is_removed': 1,
        'is_active': 0,
        'removed_reason': reason,
        'removed_at': now,
        'removed_by': removedBy,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// إعادة الصنف المحذوف إلى الخدمة.
  Future<void> restore(int id) async {
    await _db.update(
      'products',
      <String, Object?>{
        'is_removed': 0,
        'is_active': 1,
        'removed_reason': null,
        'removed_at': null,
        'removed_by': null,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// إدراج مجموعة أصناف دفعة واحدة — لقائمة البداية التي يطلبها الأدمن.
  Future<int> insertAll(List<Product> products) async {
    var count = 0;
    for (final product in products) {
      final now = DateTime.now().toIso8601String();
      await _db.insert('products', <String, Object?>{
        'name': product.name,
        'category': product.category.name,
        'sale_price': product.salePrice,
        'purchase_price': product.purchasePrice,
        'is_active': product.isActive ? 1 : 0,
        'is_removed': 0,
        'created_at': now,
        'updated_at': now,
      });
      count++;
    }
    return count;
  }
}
