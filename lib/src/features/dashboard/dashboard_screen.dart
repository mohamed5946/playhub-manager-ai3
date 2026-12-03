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
import '../account/account_screen.dart';
import '../auth/auth_controller.dart';
import '../partitions/live_partition_state.dart';
import '../partitions/live_sessions_controller.dart';
import '../partitions/partition_detail_screen.dart';
import 'dashboard_controller.dart';
import 'device_status_donut.dart';
import 'occupancy_bar_chart.dart';
import 'recent_operations_card.dart';
import 'stat_cards_row.dart';
import 'welcome_hero_card.dart';

/// لوحة التحكم — مثل الصورة المرجعية: صورة PS5 أعلى، ثم 4 كروت ملوّنة،
/// ثم حالة الأجهزة (دونات) وأعلى أوقات الإشغال (أعمدة) وآخر العمليات،
/// ثم الجلسات الشغالة الآن. كل الأرقام حقيقية من قاعدة البيانات.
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
            photoPath: user?.photoPath,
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
    this.photoPath,
  });

  final DashboardStats stats;
  final List<LivePartitionState> live;
  final String userName;
  final String roleLabel;
  final VoidCallback onShowDevices;
  final String? photoPath;

  @override
  Widget build(BuildContext context) {
    final expectedProfit = stats.todayRevenue +
        live.fold<int>(0, (sum, item) => sum + item.totalAmount);

    final sections = <Widget>[
      WelcomeHeroCard(
        userName: userName,
        roleLabel: roleLabel,
        dateText: _today(),
        onShowDevices: onShowDevices,
        photoPath: photoPath,
        onAvatarTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const AccountScreen(),
          ),
        ),
      ),
      const SizedBox(height: 18),
      StatCardsRow(stats: stats, expectedProfit: expectedProfit),
      const SizedBox(height: 18),
      _PanelsRow(stats: stats),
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

/// صف البطاقات الثلاث: حالة الأجهزة، أوقات الإشغال، آخر العمليات.
/// في العرض الضيق تتكدّس فوق بعضها.
class _PanelsRow extends StatelessWidget {
  const _PanelsRow({required this.stats});

  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final donut = DeviceStatusDonut(
      available: stats.availablePartitions,
      running: stats.runningCount,
      maintenance: stats.maintenanceCount,
      disabled: stats.disabledCount,
      occupancyPercent: stats.occupancyPercent,
    );
    final chart = OccupancyBarChart(buckets: stats.hourlyBuckets);
    final recent = RecentOperationsCard(operations: stats.recentOperations);

    if (width >= 1100) {
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: donut),
            const SizedBox(width: 12),
            Expanded(child: chart),
            const SizedBox(width: 12),
            Expanded(child: recent),
          ],
        ),
      );
    }
    return Column(
      children: <Widget>[
        donut,
        const SizedBox(height: 12),
        chart,
        const SizedBox(height: 12),
        recent,
      ],
    );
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
