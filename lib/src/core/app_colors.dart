import 'package:flutter/material.dart';

/// لوحة ألوان Apple HIG (الوضع الداكن) — الألوان التي تستخدمها Apple في
/// برامجها فقط. خلفية سوداء مسطحة، زجاج مصقول، وأخضر واحد كلون مميز.
/// لا أزرق ولا سماوي ولا تركوازي ولا نيلي في أي مكان.
class AppColors {
  AppColors._();

  // Apple systemBackground / secondary / tertiary (dark).
  static const Color background = Color(0xFF000000);
  static const Color surface = Color(0xFF1C1C1E);
  static const Color surfaceElevated = Color(0xFF2C2C2E);
  static const Color surfaceHighest = Color(0xFF2C2C2E);
  static const Color outline = Color(0xFF38383A);

  // Apple systemGreen (dark) — اللون المميز الوحيد.
  static const Color primary = Color(0xFF30D158);
  static const Color primaryLight = Color(0xFF63DE84);
  static const Color accent = Color(0xFF30D158);
  static const Color accentSoft = Color(0xFF8BE0A4);

  // Apple label / secondaryLabel / systemGray.
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0x99EBEBF5);
  static const Color textDisabled = Color(0xFF8E8E93);

  // Apple system colors (dark).
  static const Color success = Color(0xFF30D158);
  static const Color running = Color(0xFFFF9F0A);
  static const Color warning = Color(0xFFFFD60A);
  static const Color danger = Color(0xFFFF453A);
  static const Color vip = Color(0xFFBF5AF2);

  // زجاج Apple المصقول (Liquid Glass).
  static const Color glassFill = Color(0x14FFFFFF);
  static const Color glassBorder = Color(0x24FFFFFF);
  static const Color glassTopEdge = Color(0x38FFFFFF);

  /// لون حالة الجهاز كما يظهر في البطاقات وفي شبكة الأجهزة.
  static Color forStatus(String status) {
    switch (status) {
      case 'running':
        return running;
      case 'paused':
        return warning;
      case 'maintenance':
        return danger;
      case 'disabled':
        return textDisabled;
      default:
        return accent;
    }
  }
}
