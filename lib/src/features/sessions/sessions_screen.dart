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
import '../../data/models/session_type.dart';
import '../partitions/live_partition_state.dart';
import '../partitions/live_sessions_controller.dart';
import '../partitions/partition_detail_screen.dart';

/// شاشة الجلسات — كل الجلسات الشغالة الآن في قائمة واحدة:
/// الوحدة، نوع الجلسة، المدة، مبلغ اللعب، الطلبات، الإجمالي.
/// الضغط على جلسة يفتح تفاصيل وحدتها.
class SessionsScreen extends ConsumerWidget {
  const SessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveSessionsProvider);

    return AppBackground(
      child: live.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => EmptyState(
          icon: Icons.error_outline,
          title: 'تعذّر تحميل الجلسات',
          message: error.toString(),
        ),
        data: (items) {
          final active = items.where((item) => item.hasSession).toList();
          if (active.isEmpty) {
            return const EmptyState(
              icon: Icons.play_circle_outline,
              title: 'لا توجد جلسات شغالة',
              message: 'ابدأ جلسة من شاشة الأجهزة وستظهر هنا مباشرة.',
            );
          }
          return StaggeredListView(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
            itemCount: active.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: SectionHeader(
                    title: 'الجلسات الشغالة الآن',
                    icon: Icons.play_circle_outline,
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SessionCard(item: active[index - 1]),
              );
            },
          );
        },
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.item});

  final LivePartitionState item;

  @override
  Widget build(BuildContext context) {
    final session = item.session!;
    final typeLabel = session.sessionType == SessionType.fixed
        ? 'ثابتة'
        : session.sessionType == SessionType.vip
            ? 'VIP'
            : 'مفتوحة';
    return GlassCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PartitionDetailScreen(partitionId: item.partition.id),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.accent.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.sports_esports,
                  size: 18,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.partition.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: session.sessionType == SessionType.vip
                      ? AppColors.vip.withOpacity(0.16)
                      : AppColors.primary.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  typeLabel,
                  style: TextStyle(
                    color: session.sessionType == SessionType.vip
                        ? AppColors.vip
                        : AppColors.primaryLight,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (item.isOvertime) ...<Widget>[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'تجاوز الوقت +${item.overtimeMinutes} دقيقة',
                    style: const TextStyle(
                      color: AppColors.warning,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              _MiniStat(
                label: 'المدة',
                value: DurationText.clock(item.elapsed),
              ),
              _MiniStat(
                label: 'اللعب',
                value: Money.format(item.playAmount),
              ),
              _MiniStat(
                label: 'الطلبات',
                value: Money.format(item.extrasAmount),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    const Text(
                      'الإجمالي',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      Money.format(item.totalAmount),
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
