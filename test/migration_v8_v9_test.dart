import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/migrations.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  Future<List<String>> columns(Database db, String table) async {
    final rows = await db.rawQuery('PRAGMA table_info($table)');
    return rows.map((row) => row['name'] as String).toList();
  }

  test('الترحيل v8 ينشئ جدول العملاء وأعمدة الولاء', () async {
    final database = await AppDatabase.openInMemory();
    final db = database.database;

    final version = await db.rawQuery('PRAGMA user_version');
    expect(version.first.values.first, currentSchemaVersion);
    expect(currentSchemaVersion, 9);

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' ORDER BY name",
    );
    final names = tables.map((row) => row['name'] as String).toList();
    expect(names, contains('customers'));

    final customerColumns = await columns(db, 'customers');
    expect(customerColumns, containsAll(<String>[
      'id',
      'name',
      'mobile',
      'visits',
      'total_discount_piasters',
      'created_at',
      'updated_at',
    ]));
    expect(await columns(db, 'sessions'), contains('customer_mobile'));
    expect(await columns(db, 'invoices'),
        containsAll(<String>['customer_mobile', 'loyalty_discount_piasters']));

    await database.close();
  });

  test('الترحيل v9 يضيف أعمدة الوقت الإضافي على الفواتير', () async {
    final database = await AppDatabase.openInMemory();
    final db = database.database;

    expect(await columns(db, 'invoices'), containsAll(<String>[
      'overtime_minutes',
      'overtime_amount_piasters',
      'overtime_charged',
    ]));

    await database.close();
  });

  test('الترقية من الإصدار 7 تحفظ الفواتير القديمة وتضيف أعمدة v8 و v9', () async {
    final directory =
        await Directory.systemTemp.createTemp('playhub_migration_v8v9');
    final path = p.join(directory.path, 'legacy_v7.db');

    // قاعدة قديمة على الإصدار 7 بفاتورة وجلسة.
    final legacy = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 7,
        onCreate: (Database db, int version) =>
            applyMigrations(db, 0, version),
      ),
    );
    final now = DateTime.now().toIso8601String();
    await legacy.insert('partitions', <String, Object?>{
      'name': 'Partition 1',
      'device_type': 'PS4',
      'room_class': 'standard',
      'status': 'available',
      'archived': 0,
      'created_at': now,
      'updated_at': now,
    });
    await legacy.insert('sessions', <String, Object?>{
      'partition_id': 1,
      'session_type': 'fixed',
      'status': 'ended',
      'started_at': now,
      'paused_seconds': 0,
      'fixed_minutes': 60,
      'fixed_amount': 4000,
      'rate_snapshot': 6000,
      'rounding_snapshot': 'perMinute',
      'min_minutes_snapshot': 0,
      'min_amount_snapshot': 0,
      'play_amount': 4000,
      'extras_amount': 0,
      'discount_amount': 0,
      'total_amount': 4000,
      'players_count': 1,
      'customer_name': 'عميل قديم',
      'created_at': now,
      'updated_at': now,
    });
    await legacy.insert('invoices', <String, Object?>{
      'invoice_number': 'INV-00001',
      'session_id': 1,
      'play_amount': 4000,
      'extras_amount': 0,
      'additional_amount': 0,
      'discount_amount': 0,
      'total_amount': 4000,
      'payment_method': 'cash',
      'cash_amount': 4000,
      'electronic_amount': 0,
      'customer_name': 'عميل قديم',
      'created_at': now,
    });
    await legacy.close();

    // فتح القاعدة بالإصدار الحالي يشغّل ترقيتي v8 و v9.
    final database = await AppDatabase.open(filePath: path);
    final db = database.database;

    final version = await db.rawQuery('PRAGMA user_version');
    expect(version.first.values.first, currentSchemaVersion);

    final invoices = await db.query('invoices');
    expect(invoices.length, 1);
    expect(invoices.first['total_amount'], 4000);
    expect(invoices.first['customer_name'], 'عميل قديم');
    // الأعمدة الجديدة بقيمها الافتراضية على الصفوف القديمة.
    expect(invoices.first['overtime_minutes'], 0);
    expect(invoices.first['overtime_amount_piasters'], 0);
    expect(invoices.first['overtime_charged'], 0);
    expect(invoices.first['loyalty_discount_piasters'], 0);
    expect(invoices.first['customer_mobile'], isNull);

    final sessions = await db.query('sessions');
    expect(sessions.length, 1);
    expect(sessions.first['customer_mobile'], isNull);

    final customers = await db.query('customers');
    expect(customers, isEmpty);

    await database.close();
  });
}
