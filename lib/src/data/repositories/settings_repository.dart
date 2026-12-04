import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/app_settings.dart';
import '../models/pricing_config.dart';

/// إعدادات المحل وقواعد التسعير العامة. المبالغ كلها بالأقروش.
class SettingsRepository {
  SettingsRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  Future<PricingConfig> loadPricing({DatabaseExecutor? executor}) async {
    final db = executor ?? _db;
    final rows = await db.query('pricing_config', where: 'id = 1');
    if (rows.isEmpty) {
      final now = DateTime.now().toIso8601String();
      await db.insert('pricing_config', <String, Object?>{
        ...PricingConfig.empty.toMap(),
        'updated_at': now,
      });
      return PricingConfig.empty;
    }
    return PricingConfig.fromMap(rows.first);
  }

  Future<void> savePricing(
    PricingConfig config, {
    DatabaseExecutor? executor,
  }) async {
    await (executor ?? _db).insert(
      'pricing_config',
      <String, Object?>{
        ...config.toMap(),
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<AppSettings> loadAppSettings() async {
    final rows = await _db.query('settings');
    final map = <String, String>{
      for (final row in rows) row['key'] as String: row['value'] as String,
    };
    return AppSettings(
      shopName: map['shop_name'] ?? AppSettings.defaults.shopName,
      invoicePrefix:
          map['invoice_prefix'] ?? AppSettings.defaults.invoicePrefix,
      autoBackupEnabled: (map['auto_backup_enabled'] ?? '1') == '1',
      backupRetentionCount: int.tryParse(map['backup_retention_count'] ?? '') ??
          AppSettings.defaults.backupRetentionCount,
      backupFolderPath:
          map['backup_folder_path'] ?? AppSettings.defaults.backupFolderPath,
      lastBackupDate:
          map['last_backup_date'] == null || map['last_backup_date']!.isEmpty
              ? null
              : DateTime.tryParse(map['last_backup_date']!),
      loyaltyDiscountPercent:
          (int.tryParse(map['loyalty_discount_percent'] ?? '') ??
                  AppSettings.defaults.loyaltyDiscountPercent)
              .clamp(0, 100),
      loyaltyDiscountScope: LoyaltyDiscountScope.fromName(
        map['loyalty_discount_scope'],
      ),
    );
  }

  Future<void> saveAppSettings(AppSettings settings) async {
    final entries = <String, String>{
      'shop_name': settings.shopName,
      'invoice_prefix': settings.invoicePrefix,
      'auto_backup_enabled': settings.autoBackupEnabled ? '1' : '0',
      'backup_retention_count': settings.backupRetentionCount.toString(),
      'backup_folder_path': settings.backupFolderPath,
      'last_backup_date': settings.lastBackupDate?.toIso8601String() ?? '',
      'loyalty_discount_percent':
          settings.loyaltyDiscountPercent.toString(),
      'loyalty_discount_scope': settings.loyaltyDiscountScope.key,
    };
    await _db.transaction((Transaction txn) async {
      for (final entry in entries.entries) {
        await txn.insert(
          'settings',
          <String, Object?>{'key': entry.key, 'value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<String> read(String key, {String fallback = ''}) async {
    final rows = await _db.query(
      'settings',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object?>[key],
      limit: 1,
    );
    if (rows.isEmpty) {
      return fallback;
    }
    return rows.first['value'] as String;
  }

  Future<void> write(String key, String value,
      {DatabaseExecutor? executor}) async {
    await (executor ?? _db).insert(
      'settings',
      <String, Object?>{'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// هل اكتمل الإعداد الأولي؟ وجود باسورد الأدمن هو مؤشّره.
  Future<bool> isSetupComplete() async {
    final rows = await _db.query(
      'admin_credentials',
      columns: <String>['id'],
      where: 'id = 1',
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> markSetupComplete({DatabaseExecutor? executor}) async {
    await write(
      'setup_completed_at',
      DateTime.now().toIso8601String(),
      executor: executor,
    );
  }
}
