import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_colors.dart';
import '../core/widgets/floating_nav_bar.dart';
import '../features/auth/auth_controller.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/partitions/partitions_screen.dart';
import '../features/records/records_screen.dart';
import '../features/settings/settings_screen.dart';

/// الهيكل الرئيسي — شريط تنقل سفلي عائم وشاشات معلّقة.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  void _select(int index) {
    if (index != _index) {
      // الإعدادات تُقفل تلقائيًا عند الخروج منها.
      ref.read(authControllerProvider.notifier).lockSettings();
    }
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).valueOrNull?.user;
    final isOwner = user?.role.canManageSettings ?? false;

    final items = <NavItem>[
      const NavItem(icon: Icons.space_dashboard_outlined, label: 'لوحة التحكم'),
      const NavItem(icon: Icons.sports_esports_outlined, label: 'الأجهزة'),
      const NavItem(icon: Icons.receipt_long_outlined, label: 'السجلات'),
      if (isOwner) const NavItem(icon: Icons.tune, label: 'الإعدادات'),
    ];

    return Scaffold(
      body: Column(
        children: <Widget>[
          _TopBar(userName: user?.displayName ?? user?.username ?? ''),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: <Widget>[
                const DashboardScreen(),
                const PartitionsScreen(),
                const RecordsScreen(),
                if (isOwner) const SettingsScreen(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: FloatingNavBar(
          items: items,
          currentIndex: _index.clamp(0, items.length - 1),
          onTap: _select,
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.userName});

  final String userName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 14, 0),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: <Color>[AppColors.primary, AppColors.accent],
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.sports_esports,
              size: 18,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'PlayHub Manager',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          if (userName.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.outline),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.person_outline,
                      size: 14, color: AppColors.textSecondary),
                  const SizedBox(width: 6),
                  Text(
                    userName,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).signOut();
            },
            icon: const Icon(Icons.logout, size: 19),
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
