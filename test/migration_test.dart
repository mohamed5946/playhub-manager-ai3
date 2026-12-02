import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/migrations.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/product_category.dart';
import 'package:playhub_manager/src/data/repositories/product_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  test('المخطط الأساسي يُنشأ بكل جداوله', () async {
    final database = await AppDatabase.openInMemory();

    final tables = await database.database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name",
    );
    final names = tables.map((row) => row['name'] as String).toList();

    expect(names, contains('users'));
    expect(names, contains('admin_credentials'));
    expect(names, contains('partitions'));
    expect(names, contains('products'));
    expect(names, contains('sessions'));
    expect(names, contains('order_items'));
    expect(names, contains('invoices'));
    expect(names, contains('audit_log'));
    expect(names, contains('diagnostics_log'));
    expect(names, contains('settings'));
    expect(names, contains('pricing_config'));

    await database.close();
  });

  test('إصدار المخطط يُسجَّل في قاعدة البيانات', () async {
    final database = await AppDatabase.openInMemory();

    final rows = await database.database.rawQuery('PRAGMA user_version');
    expect(rows.first.values.first, currentSchemaVersion);

    await database.close();
  });

  test('الترحيل لا يمسح البيانات الموجودة عند إعادة التطبيق', () async {
    final database = await AppDatabase.openInMemory();
    final products = ProductRepository(database);
    await products.create(
      name: 'شاي',
      category: ProductCategory.hotDrinks,
      salePrice: 500,
    );

    // إعادة تطبيق الإصدار الأول فقط: الجداول موجودة فلا تُمسح البيانات.
    await applyMigrations(
      database.database,
      0,
      1,
      migrations: <Migration>[appMigrations.first],
    );

    final all = await products.listAll();
    expect(all.length, 1);
    expect(all.first.name, 'شاي');

    await database.close();
  });

  test('الترحيل يضيف أعمدة جديدة ويحفظ البيانات القديمة', () async {
    final database = await AppDatabase.openInMemory();
    final products = ProductRepository(database);
    await products.create(
      name: 'نسكافيه',
      category: ProductCategory.hotDrinks,
      salePrice: 1000,
    );

    const upgrade = Migration(
      version: 2,
      description: 'إضافة عمود ملاحظة للمنتج',
      statements: <String>['ALTER TABLE products ADD COLUMN note TEXT'],
    );

    await applyMigrations(
      database.database,
      1,
      2,
      migrations: <Migration>[upgrade],
    );

    final columns =
        await database.database.rawQuery('PRAGMA table_info(products)');
    final names = columns.map((row) => row['name'] as String).toList();
    expect(names, contains('note'));

    final all = await products.listAll();
    expect(all.length, 1);
    expect(all.first.name, 'نسكافيه');

    await database.close();
  });

  test('الترقية من الإصدار الأول تحوّل المبالغ إلى أقروش وتحفظ البيانات',
      () async {
    final directory =
        await Directory.systemTemp.createTemp('playhub_migration');
    final path = p.join(directory.path, 'legacy.db');

    // قاعدة بيانات قديمة على الإصدار الأول: الأعمدة المالية بالجنيه العشري.
    final legacy = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (Database db, int version) => applyMigrations(db, 0, version),
      ),
    );
    final now = DateTime.now().toIso8601String();
    await legacy.insert('partitions', <String, Object?>{
      'name': 'Partition 1',
      'device_type': 'PS4',
      'hourly_rate': 90.0,
      'room_class': 'standard',
      'status': 'available',
      'archived': 0,
      'created_at': now,
      'updated_at': now,
    });
    await legacy.insert('products', <String, Object?>{
      'name': 'شاي',
      'category': 'hotDrinks',
      'sale_price': 5.0,
      'purchase_price': 3.5,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    await legacy.insert('sessions', <String, Object?>{
      'partition_id': 1,
      'session_type': 'payAsYouPlay',
      'status': 'running',
      'started_at': now,
      'paused_seconds': 0,
      'fixed_minutes': 60,
      'fixed_amount': 40.0,
      'rate_snapshot': 60.0,
      'rounding_snapshot': 'exact',
      'min_minutes_snapshot': 0,
      'min_amount_snapshot': 0.0,
      'play_amount': 10.5,
      'extras_amount': 0.0,
      'discount_amount': 0.0,
      'total_amount': 10.5,
      'players_count': 1,
      'created_at': now,
      'updated_at': now,
    });
    await legacy.insert('order_items', <String, Object?>{
      'session_id': 1,
      'product_id': 1,
      'product_name': 'شاي',
      'category': 'hotDrinks',
      'unit_price': 5.0,
      'quantity': 2,
      'line_total': 10.0,
      'created_at': now,
    });
    await legacy.insert('invoices', <String, Object?>{
      'invoice_number': 'INV-00001',
      'session_id': 1,
      'play_amount': 60.0,
      'extras_amount': 10.0,
      'additional_amount': 0.0,
      'discount_amount': 0.0,
      'total_amount': 70.0,
      'payment_method': 'cash',
      'cash_amount': 70.0,
      'electronic_amount': 0.0,
      'created_at': now,
    });
    await legacy.close();

    // فتح القاعدة بالإصدار الحالي يشغّل الترقية.
    final database = await AppDatabase.open(filePath: path);

    final version = await database.database.rawQuery('PRAGMA user_version');
    expect(version.first.values.first, currentSchemaVersion);

    final products = ProductRepository(database);
    final all = await products.listAll();
    expect(all.length, 1);
    expect(all.first.name, 'شاي');
    expect(all.first.salePrice, 500);
    expect(all.first.purchasePrice, 350);
    expect(all.first.isRemoved, isFalse);

    final partitions = await database.database.query('partitions');
    expect((partitions.first['hourly_rate'] as int?), 9000);

    final sessions = await database.database.query('sessions');
    expect((sessions.first['rate_snapshot'] as int?), 6000);
    expect((sessions.first['fixed_amount'] as int?), 4000);
    expect((sessions.first['play_amount'] as int?), 1050);

    final orderItems = await database.database.query('order_items');
    expect((orderItems.first['unit_price'] as int?), 500);
    expect((orderItems.first['line_total'] as int?), 1000);
    expect((orderItems.first['is_removed'] as int?), 0);

    final invoices = await database.database.query('invoices');
    expect((invoices.first['total_amount'] as int?), 7000);
    expect((invoices.first['cash_amount'] as int?), 7000);

    // المفاتيح الأجنبية سليمة والبيانات الجديدة تُضاف بأرقام متسلسلة.
    final foreignKeys =
        await database.database.rawQuery('PRAGMA foreign_key_check');
    expect(foreignKeys, isEmpty);

    final newId = await products.create(
      name: 'بيبسي',
      category: ProductCategory.coldDrinks,
      salePrice: 700,
    );
    expect(newId, 2);

    await database.close();
    await directory.delete(recursive: true);
  });
}
