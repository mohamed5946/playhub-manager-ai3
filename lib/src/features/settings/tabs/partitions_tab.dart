import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/blurred_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/staggered_list.dart';
import '../../../data/models/partition.dart';
import '../../../data/models/partition_status.dart';
import '../../../providers.dart';
import '../settings_providers.dart';
import '../../partitions/live_sessions_controller.dart';
import '../partition_editor_dialog.dart';
import '../../auth/auth_controller.dart';
import '../../../core/widgets/gradient_button.dart';

/// تبويب الأجهزة / الـ Partitions — الأدمن وحده يضيف ويعدّل.
class PartitionsTab extends ConsumerWidget {
  const PartitionsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partitions = ref.watch(partitionListProvider);

    return AppBackground(
      child: partitions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => EmptyState(
          icon: Icons.error_outline,
          title: 'تعذّر تحميل الأجهزة',
          message: error.toString(),
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.weekend_outlined,
              title: 'لا توجد أجهزة',
              message: 'أضف أول Partition — غرفة بجهاز PlayStation واحد.',
            );
          }
          return _List(partitions: list);
        },
      ),
    );
  }
}

class _List extends ConsumerWidget {
  const _List({required this.partitions});

  final List<Partition> partitions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            GradientButton(
              compact: true,
              icon: Icons.add,
              onPressed: () async {
                final next = await ref
                    .read(partitionRepositoryProvider)
                    .nextPartitionNumber();
                if (!context.mounted) {
                  return;
                }
                await showBlurredDialog<bool>(
                  context: context,
                  builder: (_) =>
                      PartitionEditorDialog(suggestedNumber: next),
                );
                ref.invalidate(partitionListProvider);
              },
              child: const Text('إضافة Partition جديد'),
            ),
          ],
        ),
      ),
      for (var index = 0; index < partitions.length; index++)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: _PartitionRow(partition: partitions[index]),
        ),
    ];

    return StaggeredListView(
      padding: const EdgeInsets.only(bottom: 110),
      itemCount: sections.length,
      itemBuilder: (context, index) => sections[index],
    );
  }
}

class _PartitionRow extends ConsumerWidget {
  const _PartitionRow({required this.partition});

  final Partition partition;

  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(partitionRepositoryProvider);
    final hasActive = await repository.hasActiveSession(partition.id);
    if (hasActive) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content:
                Text('لا يمكن تعطيل وحدة عليها جلسة نشطة — أنهِ الجلسة أولًا.'),
          ),
        );
      return;
    }
    final hasHistory = await repository.hasFinancialHistory(partition.id);
    if (!context.mounted) {
      return;
    }
    final confirmed = await showBlurredDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تعطيل الوحدة'),
        content: Text(
          hasHistory
              ? 'على هذه الوحدة سجل مالي أو جلسات سابقة، لذلك تُعطَّل ولا تُحذف — تبقى في التقارير والتاريخ.'
              : 'سيتم تعطيل الوحدة وإخفاؤها من شاشة التشغيل والبيع.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          GradientButton(
            compact: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('تعطيل'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    await repository.setStatus(partition.id, PartitionStatus.disabled);
    await ref.read(auditServiceProvider).record(
          action: 'تعطيل Partition',
          actor: ref.read(authControllerProvider).valueOrNull?.user?.username ??
              '—',
          actorUserId:
              ref.read(authControllerProvider).valueOrNull?.user?.id,
          entityType: 'partition',
          entityId: partition.id,
          details: partition.name,
          beforeJson: <String, Object?>{'status': partition.status.name},
          afterJson: const <String, Object?>{
            'status': 'disabled',
          },
        );
    await ref.read(liveSessionsProvider.notifier).reload();
    ref.invalidate(partitionListProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = partition.status;
    final color = AppColors.forStatus(status.name);

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.sports_esports, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  partition.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${partition.deviceType}${partition.deviceModel == null ? '' : ' • ${partition.deviceModel}'} • ${partition.roomClass.label} • ${status.label}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                Text(
                  partition.hasOwnRate
                      ? 'سعر الساعة: ${Money.format(partition.hourlyRate!)}'
                      : 'يرث السعر الفردي الأساسي',
                  style: const TextStyle(
                    color: AppColors.textDisabled,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'تعديل',
            onPressed: () => showBlurredDialog<bool>(
              context: context,
              builder: (_) => PartitionEditorDialog(existing: partition),
            ),
            icon: const Icon(Icons.edit_outlined, size: 18),
            color: AppColors.textSecondary,
          ),
          IconButton(
            tooltip: status == PartitionStatus.disabled ? 'تفعيل' : 'تعطيل',
            onPressed: () async {
              final next = status == PartitionStatus.disabled
                  ? PartitionStatus.available
                  : PartitionStatus.disabled;
              await ref
                  .read(partitionRepositoryProvider)
                  .setStatus(partition.id, next);
              await ref.read(auditServiceProvider).record(
                    action: next == PartitionStatus.disabled
                        ? 'تعطيل Partition'
                        : 'تفعيل Partition',
                    actor: ref
                            .read(authControllerProvider)
                            .valueOrNull
                            ?.user
                            ?.username ??
                        '—',
                    actorUserId: ref
                        .read(authControllerProvider)
                        .valueOrNull
                        ?.user
                        ?.id,
                    entityType: 'partition',
                    entityId: partition.id,
                    details: partition.name,
                    beforeJson: <String, Object?>{'status': status.name},
                    afterJson: <String, Object?>{'status': next.name},
                  );
              await ref.read(liveSessionsProvider.notifier).reload();
              ref.invalidate(partitionListProvider);
            },
            icon: Icon(
              status == PartitionStatus.disabled
                  ? Icons.play_circle_outline
                  : Icons.pause_circle_outline,
              size: 19,
            ),
            color: status == PartitionStatus.disabled
                ? AppColors.success
                : AppColors.warning,
          ),
          IconButton(
            tooltip: 'أرشفة',
            onPressed: () => _archive(context, ref),
            icon: const Icon(Icons.archive_outlined, size: 19),
            color: AppColors.danger,
          ),
        ],
      ),
    );
  }
}
