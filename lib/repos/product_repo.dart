import '../data/audit.dart';
import '../data/database.dart';

class Cat {
  static const hot = 'hot';
  static const cold = 'cold';
  static const food = 'food';
  static const snack = 'snack';
  static const all = [hot, cold, food, snack];

  static String label(String c) => switch (c) {
        hot => 'مشروبات ساخنة',
        cold => 'مشروبات ساقعة',
        food => 'مأكولات',
        _ => 'سناكس',
      };
}

class ProductRepo {
  static Future<List<Map<String, Object?>>> all({String? category, bool onlyActive = false}) {
    final where = <String>[];
    final args = <Object?>[];
    if (category != null) {
      where.add('category = ?');
      args.add(category);
    }
    if (onlyActive) where.add('active = 1');
    return AppDb.db.query('products',
        where: where.isEmpty ? null : where.join(' AND '), whereArgs: args, orderBy: 'category, name');
  }

  static Future<int> create({
    required String name,
    required String category,
    required double price,
    double? cost,
    double stock = 0,
    bool trackStock = false,
    double? reorder,
    String? sku,
  }) async {
    final id = await AppDb.db.insert('products', {
      'name': name,
      'category': category,
      'sale_price': price,
      'cost_price': cost,
      'stock': stock,
      'track_stock': trackStock ? 1 : 0,
      'reorder_level': reorder,
      'sku': sku,
      'active': 1,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    await Audit.log('إضافة منتج', entity: 'product:$id', after: {'name': name, 'category': category, 'price': price});
    return id;
  }

  static Future<void> update(int id, Map<String, Object?> values) async {
    final r = await AppDb.db.query('products', where: 'id = ?', whereArgs: [id], limit: 1);
    final before = r.isEmpty ? null : r.first;
    await AppDb.db.update('products', values, where: 'id = ?', whereArgs: [id]);
    final priceChanged = values.containsKey('sale_price') && before?['sale_price'] != values['sale_price'];
    await Audit.log(priceChanged ? 'تعديل سعر منتج' : 'تعديل منتج',
        entity: 'product:$id', before: before, after: values);
  }

  /// منتج له مبيعات يُوقَف بدل الحذف، وغير ذلك يُحذف.
  static Future<String> deleteOrDeactivate(int id) async {
    final r = await AppDb.db.rawQuery('SELECT COUNT(*) c FROM session_items WHERE product_id = ?', [id]);
    final m = await AppDb.db.rawQuery('SELECT COUNT(*) c FROM stock_moves WHERE product_id = ?', [id]);
    if ((r.first['c'] as int) > 0 || (m.first['c'] as int) > 0) {
      await AppDb.db.update('products', {'active': 0}, where: 'id = ?', whereArgs: [id]);
      await Audit.log('إيقاف منتج', entity: 'product:$id');
      return 'deactivated';
    }
    await AppDb.db.delete('products', where: 'id = ?', whereArgs: [id]);
    await Audit.log('حذف منتج', entity: 'product:$id');
    return 'deleted';
  }

  /// حركة مخزون: add | loss | sale | return
  static Future<void> moveStock(int productId, String kind, double qty,
      {String? reason, int? userId}) async {
    final sign = (kind == 'add' || kind == 'return') ? 1 : -1;
    await AppDb.db.transaction((t) async {
      await t.rawUpdate('UPDATE products SET stock = stock + ? WHERE id = ?', [sign * qty, productId]);
      await t.insert('stock_moves', {
        'product_id': productId,
        'kind': kind,
        'qty': qty,
        'reason': reason,
        'user_id': userId,
        'ts': DateTime.now().millisecondsSinceEpoch,
      });
    });
    if (kind == 'loss') {
      await Audit.log('تلف/فقد مخزون', entity: 'product:$productId', after: {'qty': qty, 'reason': reason});
    }
  }

  static Future<List<Map<String, Object?>>> lowStock() => AppDb.db.rawQuery(
      'SELECT * FROM products WHERE active = 1 AND track_stock = 1 AND reorder_level IS NOT NULL AND stock <= reorder_level ORDER BY stock');

  static Future<List<Map<String, Object?>>> movements({int limit = 200}) => AppDb.db.rawQuery('''
      SELECT m.*, p.name AS product_name FROM stock_moves m
      JOIN products p ON p.id = m.product_id ORDER BY m.ts DESC LIMIT ?''', [limit]);

  /// تقرير حركة المنتجات: مبيعات وكميات وهامش ربح.
  static Future<List<Map<String, Object?>>> salesReport(int fromMs, int toMs) => AppDb.db.rawQuery('''
      SELECT i.name, SUM(i.qty) AS qty, SUM(i.qty * i.price) AS revenue,
             SUM(i.qty * IFNULL(p.cost_price, 0)) AS cost
      FROM session_items i
      JOIN sessions s ON s.id = i.session_id AND s.status = 'paid'
      LEFT JOIN products p ON p.id = i.product_id
      WHERE i.ts BETWEEN ? AND ?
      GROUP BY i.name ORDER BY revenue DESC''', [fromMs, toMs]);
}
