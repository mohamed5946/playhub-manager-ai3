import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/migrations.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/pricing_config.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  test('قاعدة جديدة تحمل إصدار المخطط 7 وعمودي الترحيل', () async {
    final database = await AppDatabase.openInMemory();
    expect(currentSchemaVersion, 7);

    final rows = await database.database.rawQuery('PRAGMA user_version');
    expect(rows.first.values.first, 7);

    final invoiceColumns = await database.database.rawQuery(
      "SELECT name FROM pragma_table_info('invoices')",
    );
    final invoiceNames =
        invoiceColumns.map((row) => row['name'] as String).toList();
    expect(invoiceNames, contains('duration_minutes'));

    final pricingColumns = await database.database.rawQuery(
      "SELECT name FROM pragma_table_info('pricing_config')",
    );
    final pricingNames =
        pricingColumns.map((row) => row['name'] as String).toList();
    expect(pricingNames, contains('multi_hourly_rate'));

    await database.close();
  });

  test('الترحيل v5 ← v6: المالتي يساوي الفردي والتقريب يصبح بالدقيقة', () async {
    // قاعدة خام يطبَّق عليها الترحيل 1..5 فقط — حالة v5 حقيقية.
    final raw = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await applyMigrations(
      raw,
      0,
      5,
      migrations: appMigrations.sublist(0, 5),
    );
    await raw.execute('PRAGMA user_version = 5');

    // صف تسعير قديم: فردي 40 جنيهًا، تقريب لأعلى 5، وقاعدة جماعية.
    await raw.insert('pricing_config', <String, Object?>{
      'id': 1,
      'base_hourly_rate': 4000,
      'rounding_mode': 'nearest5',
      'min_minutes': 0,
      'min_amount': 0,
      'vip_multiplier': 1.5,
      'group_play_mode': 'percent',
      'group_play_amount': 1000,
      'group_play_percent': 10.0,
      'group_play_hourly_rate': 0,
      'updated_at': DateTime.now().toIso8601String(),
    });

    await applyMigrations(raw, 5, 6, migrations: <Migration>[appMigrations[5]]);

    final rows = await raw.query('pricing_config', where: 'id = 1');
    expect(rows.length, 1);
    final row = rows.first;
    expect(row['multi_hourly_rate'], 4000);
    expect(row['rounding_mode'], 'perMinute');
    expect(row['group_play_mode'], 'percent');
    expect(row['group_play_amount'], 1000);
    expect(row['group_play_percent'], 10.0);

    final invoiceColumns = await raw.rawQuery(
      "SELECT name FROM pragma_table_info('invoices')",
    );
    final names = invoiceColumns.map((row) => row['name'] as String).toList();
    expect(names, contains('duration_minutes'));

    await raw.close();
  });

  test('حفظ وقراءة التسعير الجديد يحافظان على المالتي والتقريب', () async {
    final database = await AppDatabase.openInMemory();
    final settings = SettingsRepository(database);
    final loaded = await settings.loadPricing();
    await settings.savePricing(
      loaded.copyWith(
        baseHourlyRate: 4000,
        multiHourlyRate: 6000,
        roundingMode: PricingConfig.empty.roundingMode,
      ),
    );
    final again = await settings.loadPricing();
    expect(again.baseHourlyRate, 4000);
    expect(again.multiHourlyRate, 6000);
    expect(again.roundingMode.name, 'perMinute');
    await database.close();
  });
}
