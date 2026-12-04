import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/duration_text.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/staggered_grid.dart';
import '../../data/models/session_status.dart';
import 'live_partition_state.dart';
import 'live_sessions_controller.dart';
import 'partition_detail_screen.dart';

/// شبكة الأجهزة — كل بطاقة غرفة واحدة بجهازها وحالتها وجلستها.
class PartitionsScreen extends ConsumerWidget {
  const PartitionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveSessionsProvider);

    return AppBackground(
      child: live.when(
        loading: () => const Center(
          child: CircularProgressIndicator(),
        ),
        error: (error, stack) => EmptyState(
          icon: Icons.error_outline,
          title: 'تعذّر تحميل الأجهزة',
          message: error.toString(),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyState(
              icon: Icons.weekend_outlined,
              title: 'لا توجد أجهزة بعد',
              message:
                  'الأدمن يحدد عدد الـ Partitions من الإعدادات ويضيف وحدات جديدة في أي وقت.',
            );
          }
          return _Grid(items: items);
        },
      ),
    );
  }
}

class _Grid extends ConsumerWidget {
  const _Grid({required this.items});

  final List<LivePartitionState> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1500
        ? 4
        : width >= 1100
            ? 3
            : width >= 720
                ? 2
                : 1;

    return StaggeredGrid(
      itemCount: items.length,
      crossAxisCount: columns,
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 120),
      itemBuilder: (context, index) {
        final item = items[index];
        return _PartitionCard(item: item);
      },
    );
  }
}

class _PartitionCard extends StatelessWidget {
  const _PartitionCard({required this.item});

  final LivePartitionState item;

  @override
  Widget build(BuildContext context) {
    final partition = item.partition;
    final status = partition.status;
    final color = AppColors.forStatus(status.name);
    final session = item.session;

    return GlassCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PartitionDetailScreen(partitionId: partition.id),
        ),
      ),
      padding: EdgeInsets.zero,
      borderColor: session == null ? null : color.withOpacity(0.6),
      glow: session != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(20),
            ),
            child: Image.asset(
              'assets/images/controller_card.jpg',
              height: 84,
              fit: BoxFit.cover,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            partition.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${partition.deviceType}${partition.deviceModel == null ? '' : ' • ${partition.deviceModel}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusDot(label: status.label, color: color),
                  ],
                ),
                const SizedBox(height: 10),
                if (session == null) ...<Widget>[
                  const Text(
                    'لا توجد جلسة على هذا الجهاز',
                    style:
                        TextStyle(color: AppColors.textDisabled, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                  const Row(
                    children: <Widget>[
                      Icon(Icons.play_circle_outline,
                          size: 16, color: AppColors.accent),
                      SizedBox(width: 6),
                      Text(
                        'اضغط لبدء جلسة',
                        style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ] else ...<Widget>[
                  Row(
                    children: <Widget>[
                      const Icon(Icons.timer_outlined,
                          size: 15, color: AppColors.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        DurationText.clock(item.elapsed),
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (session.status == SessionStatus.paused)
                        const Icon(Icons.pause_circle,
                            size: 17, color: AppColors.warning),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      Money.format(item.totalAmount),
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'لعب ${Money.format(item.playAmount)} • طلبات ${Money.format(item.extrasAmount)}',
                      style: const TextStyle(
                          color: AppColors.textSecondary, fontSize: 11.5),
                    ),
                  ),
                  if (item.isOvertime) ...<Widget>[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.warning.withOpacity(0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.warning_amber_outlined,
                            size: 15,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'تجاوز الوقت +${item.overtimeMinutes} دقيقة — زيادة ${Money.format(item.overtimeAmount)}',
                              style: const TextStyle(
                                color: AppColors.warning,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// نقطة ملوّنة + نص الحالة — مثل بطاقة الجهاز في الصورة المرجعية.
class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
