import 'package:flutter/material.dart';

/// لوحة ألوان هوية Dark Gaming Glass: أسود و Navy مع Electric Blue و Cyan.
class AppColors {
  AppColors._();

  static const Color background = Color(0xFF05070E);
  static const Color surface = Color(0xFF0C1220);
  static const Color surfaceElevated = Color(0xFF141D33);
  static const Color surfaceHighest = Color(0xFF1C2740);
  static const Color outline = Color(0xFF2A3654);

  static const Color primary = Color(0xFF2E6BFF);
  static const Color primaryLight = Color(0xFF5B8CFF);
  static const Color accent = Color(0xFF22D3EE);
  static const Color accentSoft = Color(0xFF67E8F9);

  static const Color textPrimary = Color(0xFFE9EFFA);
  static const Color textSecondary = Color(0xFF95A6C6);
  static const Color textDisabled = Color(0xFF5D6B87);

  static const Color success = Color(0xFF34D399);
  static const Color warning = Color(0xFFFBBF24);
  static const Color danger = Color(0xFFF87171);
  static const Color vip = Color(0xFFC084FC);

  /// لون حالة الجهاز كما يظهر في البطاقات وفي شبكة الأجهزة.
  static Color forStatus(String status) {
    switch (status) {
      case 'running':
        return success;
      case 'paused':
        return warning;
      case 'maintenance':
        return vip;
      case 'disabled':
        return textDisabled;
      default:
        return accent;
    }
  }
}
