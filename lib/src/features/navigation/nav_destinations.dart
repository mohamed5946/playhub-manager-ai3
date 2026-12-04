import 'package:flutter/material.dart';

/// وجهة تنقّل واحدة في القايمة الجانبية اليمنى.
class NavDestination {
  const NavDestination({
    required this.id,
    required this.icon,
    required this.label,
    this.ownerOnly = false,
  });

  /// معرّف ثابت يُستخدم للتنقّل البرمجي (مثلاً زر التحديثات).
  final String id;
  final IconData icon;
  final String label;

  /// تظهر للمالك فقط.
  final bool ownerOnly;
}

/// ترتيب القايمة الجانبية — نفس ترتيب لوحة التصميم المعتمدة.
const List<NavDestination> navDestinations = <NavDestination>[
  NavDestination(
    id: 'dashboard',
    icon: Icons.space_dashboard_outlined,
    label: 'لوحة التحكم',
  ),
  NavDestination(
    id: 'partitions',
    icon: Icons.sports_esports_outlined,
    label: 'الأجهزة',
  ),
  NavDestination(
    id: 'sessions',
    icon: Icons.play_circle_outline,
    label: 'الجلسات',
  ),
  NavDestination(
    id: 'invoices',
    icon: Icons.receipt_long_outlined,
    label: 'الفواتير',
  ),
  NavDestination(
    id: 'products',
    icon: Icons.inventory_2_outlined,
    label: 'المنتجات والمخزون',
  ),
  NavDestination(
    id: 'tournaments',
    icon: Icons.emoji_events_outlined,
    label: 'البطولات',
  ),
  NavDestination(
    id: 'reports',
    icon: Icons.bar_chart_outlined,
    label: 'التقارير',
  ),
  NavDestination(
    id: 'records',
    icon: Icons.history_outlined,
    label: 'السجلات',
  ),
  NavDestination(
    id: 'settings',
    icon: Icons.tune,
    label: 'الإعدادات',
    ownerOnly: true,
  ),
  NavDestination(
    id: 'about',
    icon: Icons.info_outlined,
    label: 'حول البرنامج',
  ),
  NavDestination(
    id: 'devtools',
    icon: Icons.build_outlined,
    label: 'أدوات المطور',
  ),
  NavDestination(
    id: 'customers',
    icon: Icons.people_outline,
    label: 'العملاء',
    ownerOnly: true,
  ),
];
