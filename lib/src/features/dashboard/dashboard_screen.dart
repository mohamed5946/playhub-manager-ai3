import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/duration_text.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_list.dart';
import '../../core/widgets/stat_tile.dart';
import '../auth/auth_controller.dart';
import '../partitions/live_partition_state.dart';
import '../partitions/live_sessions_controller.dart';
import '../partitions/partition_detail_screen.dart';
import 'dashboard_controller.dart';
import 'welcome_hero_card.dart';

/// لوحة التحكم — إيراد النهاردة والجلسات الشغالة والأجهزة المتاحة ونسبة الإشغال.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key, this.onShowDevices});

  /// يُستدعى من زر "عرض الأجهزة" في بطاقة الترحيب — يبدّل تبويب الهيكل.
  final VoidCallback? onShowDevices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(dashboardProvider);
    final live = ref.watch(liveSessionsProvider);
    final user = ref.watch(authControllerProvider).valueOrNull?.user;

    return AppBackground(
      child: RefreshIndicator(
        onRefresh: () => ref.read(dashboardProvider.notifier).refresh(),
        child: stats.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => EmptyState(
            icon: Icons.error_outline,
            title: 'تعذّر تحميل لوحة التحكم',
            message: error.toString(),
          ),
          data: (data) => _Body(
            stats: data,
            live: live.valueOrNull ?? const <LivePartitionState>[],
            userName: user?.displayName ?? user?.username ?? '',
            roleLabel: user?.role.label ?? '',
            onShowDevices: onShowDevices ?? () {},
          ),
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.stats,
    required this.live,
    required this.userName,
    required this.roleLabel,
    required this.onShowDevices,
  });

  final DashboardStats stats;
  final List<LivePartitionState> live;
  final String userName;
  final String roleLabel;
  final VoidCallback onShowDevices;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1200 ? 4 : (width >= 760 ? 2 : 1);

    final sections = <Widget>[
      WelcomeHeroCard(
        userName: userName,
        roleLabel: roleLabel,
        dateText: _today(),
        onShowDevices: onShowDevices,
      ),
      const SizedBox(height: 18),
      GridView.count(
        crossAxisCount: columns,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: width >= 1200 ? 1.5 : 1.7,
        children: <Widget>[
          StatTile(
            label: 'إيراد النهاردة',
            value: Money.format(stats.todayRevenue),
            icon: Icons.payments_outlined,
            accent: AppColors.success,
            caption: 'فواتير: ${stats.todayInvoices}',
          ),
          StatTile(
            label: 'الجلسات الشغالة',
            value: stats.activeSessions.toString(),
            icon: Icons.timer_outlined,
            accent: AppColors.accent,
            caption: 'من ${stats.totalPartitions} وحدة',
          ),
          StatTile(
            label: 'الأجهزة المتاحة',
            value: stats.availablePartitions.toString(),
            icon: Icons.sports_esports_outlined,
            accent: AppColors.primaryLight,
            caption: 'جاهزة لبدء جلسة',
          ),
          StatTile(
            label: 'نسبة الإشغال',
            value: '${stats.occupancyPercent.toStringAsFixed(0)}٪',
            icon: Icons.donut_large_outlined,
            accent: AppColors.warning,
            caption: 'الجلسات الشغالة الآن',
          ),
        ],
      ),
      const SizedBox(height: 20),
      const SectionHeader(
          title: 'الجلسات الشغالة الآن', icon: Icons.play_circle_outline),
    ];

    final active = live.where((item) => item.hasSession).toList();
    if (active.isEmpty) {
      sections.add(
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 26),
          child: Text(
            'لا توجد جلسات شغالة الآن.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textDisabled, fontSize: 13.5),
          ),
        ),
      );
    } else {
      for (final item in active) {
        sections.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ActiveSessionCard(item: item),
          ),
        );
      }
    }

    return StaggeredListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 120),
      itemCount: sections.length,
      itemBuilder: (context, index) => sections[index],
    );
  }

  static String _today() {
    final now = DateTime.now();
    const months = <String>[
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    const days = <String>[
      'الإثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    return '${days[now.weekday - 1]} ${now.day} ${months[now.month - 1]} ${now.year}';
  }
}

class _ActiveSessionCard extends StatelessWidget {
  const _ActiveSessionCard({required this.item});

  final LivePartitionState item;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PartitionDetailScreen(partitionId: item.partition.id),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.accent.withOpacity(0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(Icons.sports_esports,
                size: 18, color: AppColors.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.partition.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  DurationText.clock(item.elapsed),
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          Text(
            Money.format(item.totalAmount),
            style: const TextStyle(
              color: AppColors.accent,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
