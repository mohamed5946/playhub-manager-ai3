import 'package:flutter/foundation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../services/pricing.dart';
import 'database.dart';

/// إعدادات النظام (key/value) مع ذاكرة مؤقتة. الكتابة من شاشة الإعدادات فقط.
class Settings {
  static final Map<String, String> _cache = {};

  static const defaults = <String, String>{
    'shop_name': 'PlayHub',
    'invoice_footer': 'شكرًا لزيارتكم',
    'time_format': '24',
    'autolock_minutes': '5',
    'base_hourly': '30',
    'rounding': 'minute',
    'min_minutes': '0',
    'min_amount': '0',
    'group_mode': 'none',
    'group_value': '0',
    'peak_enabled': '0',
    'peak_from': '18',
    'peak_to': '23',
    'peak_extra_percent': '0',
    'cashier_can_discount': '0',
    'cashier_can_expense': '1',
    'backup_keep': '7',
    'backup_dir': '',
    'auto_backup': '1',
    'open_hours_per_day': '12',
    'loyalty_pts_per_hour': '10',
    'loyalty_pts_per_10egp': '1',
    'loyalty_redeem_points': '100',
    'loyalty_redeem_egp': '10',
    'multi_hourly': '30',
    'auto_open_shift': '0',
    'app_bg': 'default',
    'app_bg_dim': '55',
    'tier_silver': '100',
    'tier_gold': '500',
    'tier_vip': '1500',
    'warn_minutes': '5',
    'applock_minutes': '0',
    'anim_speed': 'slow',
    'fingerprint_enabled': '0',
  };

  static Future<void> load() async {
    _cache.clear();
    final rows = await AppDb.db.query('settings');
    for (final r in rows) {
      _cache[r['key'] as String] = (r['value'] ?? '') as String;
    }
  }

  static String get(String key) => _cache[key] ?? defaults[key] ?? '';
  static double getD(String key) => double.tryParse(get(key)) ?? 0;
  static int getI(String key) => int.tryParse(get(key)) ?? 0;
  static bool getB(String key) => get(key) == '1';
  static bool has(String key) => _cache.containsKey(key);

  static Future<void> set(String key, String value) async {
    _cache[key] = value;
    await AppDb.db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> setB(String key, bool v) => set(key, v ? '1' : '0');

  /// للاختبارات فقط: يضبط قيمة في الذاكرة المؤقتة دون لمس قاعدة البيانات.
  @visibleForTesting
  static void setForTest(String key, String value) => _cache[key] = value;

  static PricingPolicy policy() => PricingPolicy(
        rounding: get('rounding'),
        minMinutes: getI('min_minutes'),
        minAmount: getD('min_amount'),
        groupMode: get('group_mode'),
        groupValue: getD('group_value'),
      );

  static bool get setupDone => get('setup_done') == '1';
}
