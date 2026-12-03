import 'package:flutter/material.dart';

/// لوحة ألوان هوية PlayHub من لوحة التصميم المعتمدة (Design System):
/// كحلي غامق + أزرق أساسي + سماوي، مع أخضر نجاح وكهرماني تحذير وأحمر خطر.
class AppColors {
  AppColors._();

  static const Color background = Color(0xFF0B1220);
  static const Color surface = Color(0xFF111827);
  static const Color surfaceElevated = Color(0xFF182338);
  static const Color surfaceHighest = Color(0xFF22304D);
  static const Color outline = Color(0xFF2A3654);

  static const Color primary = Color(0xFF4C83F6);
  static const Color primaryLight = Color(0xFF7AA5F8);
  static const Color accent = Color(0xFF55C8D9);
  static const Color accentSoft = Color(0xFF8ADCF0);

  /// تدرّج الأزرار الأساسية (Primary Gradient): #4C83F6 ← #55C8D9.
  static const List<Color> primaryGradient = <Color>[
    Color(0xFF4C83F6),
    Color(0xFF55C8D9),
  ];

  /// تدرّج الخلفية (Gaming Gradient): #0B1220 ← #1E3A8A.
  static const List<Color> gamingGradient = <Color>[
    Color(0xFF0B1220),
    Color(0xFF1E3A8A),
  ];

  /// تدرّج التمييز (Accent Gradient): #00D4FF ← #4C83F6.
  static const List<Color> accentGradient = <Color>[
    Color(0xFF00D4FF),
    Color(0xFF4C83F6),
  ];

  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFF9AA8C7);
  static const Color textDisabled = Color(0xFF5D6B87);

  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);
  static const Color vip = Color(0xFFC084FC);

  /// لون حالة الجهاز كما يظهر في البطاقات وفي شبكة الأجهزة.
  static Color forStatus(String status) {
    switch (status) {
      case 'available':
        return success;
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
