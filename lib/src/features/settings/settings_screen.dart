import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/blurred_dialog.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/staggered_entrance.dart';
import '../auth/auth_controller.dart';
import '../updates/updates_tab.dart';
import 'admin_unlock_dialog.dart';
import 'pricing_controller.dart';
import 'settings_providers.dart';
import 'tabs/backup_tab.dart';
import 'tabs/employees_tab.dart';
import 'tabs/partitions_tab.dart';
import 'tabs/pricing_tab.dart';
import 'tabs/products_tab.dart';
import 'tabs/security_tab.dart';
import 'tabs/shop_tab.dart';
import '../../core/widgets/gradient_button.dart';

/// إعدادات الأدمن — لا تظهر لأي موظف، ومفتوحة بباسورد الأدمن فقط.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  /// ترتيب تبويب التحديثات — تستخدمه القايمة الجانبية لفتحه مباشرة.
  static const int updatesTabIndex = 7;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  Timer? _idleTimer;

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  /// القفل التلقائي بعد فترة خمول يحددها الأدمن.
  void _resetIdleTimer() {
    _idleTimer?.cancel();
    final minutes = ref.read(settingsIdleTimeoutProvider).valueOrNull ?? 5;
    _idleTimer = Timer(Duration(minutes: minutes), () {
      if (mounted) {
        ref.read(authControllerProvider.notifier).lockSettings();
      }
    });
  }

  Future<void> _unlock() async {
    final opened = await showBlurredDialog<bool>(
      context: context,
      builder: (_) => const AdminUnlockDialog(),
    );
    if (opened == true && mounted) {
      _resetIdleTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final unlocked =
        ref.watch(authControllerProvider).valueOrNull?.settingsUnlocked ??
            false;

    return AppBackground(
      child: Listener(
        onPointerDown: (_) => _resetIdleTimer(),
        child: unlocked ? const _Tabs() : _Locked(onUnlock: _unlock),
      ),
    );
  }
}

class _Locked extends StatelessWidget {
  const _Locked({required this.onUnlock});

  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: StaggeredEntrance(
          index: 0,
          child: GlassCard(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.lock_outline,
                  size: 42,
                  color: AppColors.accent,
                ),
                const SizedBox(height: 14),
                const Text(
                  'الإعدادات مقفلة',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'المنتجات والأسعار والأجهزة والموظفون كلها خلف باسورد الأدمن.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    GradientButton(
                      compact: true,
                      onPressed: onUnlock,
                      icon: Icons.lock_open_outlined,
                      child: const Text('فتح الإعدادات'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tabs extends ConsumerStatefulWidget {
  const _Tabs();

  @override
  ConsumerState<_Tabs> createState() => _TabsState();
}

class _TabsState extends ConsumerState<_Tabs>
    with SingleTickerProviderStateMixin {
  static const int _tabCount = 8;
  late final TabController _controller;

  @override
  void initState() {
    super.initState();
    final initial = ref.read(settingsTabProvider).clamp(0, _tabCount - 1);
    _controller = TabController(length: _tabCount, vsync: this, initialIndex: initial);
    _controller.addListener(() {
      if (!_controller.indexIsChanging) {
        ref.read(settingsTabProvider.notifier).state = _controller.index;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final requestedTab = ref.watch(settingsTabProvider);
    if (requestedTab != _controller.index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.index != requestedTab) {
          _controller.animateTo(requestedTab.clamp(0, _tabCount - 1));
        }
      });
    }
    return Column(
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 6),
          child: Row(
            children: <Widget>[
              Icon(Icons.tune, size: 19, color: AppColors.accent),
              SizedBox(width: 10),
              Text(
                'إعدادات الأدمن',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        TabBar(
          controller: _controller,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const <Widget>[
            Tab(text: 'المنتجات'),
            Tab(text: 'أسعار اللعب'),
            Tab(text: 'الأجهزة'),
            Tab(text: 'الموظفون'),
            Tab(text: 'المحل'),
            Tab(text: 'الأمان والتدقيق'),
            Tab(text: 'النسخ الاحتياطي'),
            Tab(text: 'التحديثات'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _controller,
            children: const <Widget>[
              ProductsTab(),
              PricingTab(),
              PartitionsTab(),
              EmployeesTab(),
              ShopTab(),
              SecurityTab(),
              BackupTab(),
              UpdatesTab(),
            ],
          ),
        ),
      ],
    );
  }
}
