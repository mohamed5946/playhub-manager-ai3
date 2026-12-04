import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/duration_text.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/blurred_dialog.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_list.dart';
import '../../data/models/order_item.dart';
import '../../data/models/partition_status.dart';
import '../../data/models/session_status.dart';
import '../../data/models/session_type.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import '../checkout/checkout_screen.dart';
import '../menu/menu_sheet.dart';
import '../shared/deletion_reason_dialog.dart';
import 'live_partition_state.dart';
import 'live_sessions_controller.dart';
import 'session_actions_controller.dart';
import 'start_session_sheet.dart';
import '../../core/widgets/gradient_button.dart';

/// شاشة خاصة بوحدة واحدة: العدّاد الحي والمبلغ والطلبات وأزرار التشغيل.
class PartitionDetailScreen extends ConsumerWidget {
  const PartitionDetailScreen({super.key, required this.partitionId});

  final int partitionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = ref.watch(liveSessionsProvider);
    LivePartitionState? item;
    for (final candidate in live.valueOrNull ?? const <LivePartitionState>[]) {
      if (candidate.partition.id == partitionId) {
        item = candidate;
        break;
      }
    }

    if (item == null) {
      return const Scaffold(
        body: AppBackground(child: Center(child: CircularProgressIndicator())),
      );
    }

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: Column(
                children: <Widget>[
                  _Header(item: item),
                  Expanded(
                    child: item.hasSession
                        ? _ActiveBody(item: item)
                        : _IdleBody(item: item),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.item});

  final LivePartitionState item;

  @override
  Widget build(BuildContext context) {
    final partition = item.partition;
    final color = AppColors.forStatus(partition.status.name);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_forward),
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  partition.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${partition.deviceType}${partition.deviceModel == null ? '' : ' • ${partition.deviceModel}'} • ${partition.roomClass.label}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withOpacity(0.5)),
            ),
            child: Text(
              partition.status.label,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IdleBody extends ConsumerWidget {
  const _IdleBody({required this.item});

  final LivePartitionState item;

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final partition = item.partition;
    final config = await ref.read(settingsRepositoryProvider).loadPricing();
    final rate = ref.read(pricingServiceProvider).effectiveHourlyRate(
          config: config,
          sessionType: SessionType.payAsYouPlay,
          roomClass: partition.roomClass,
          partitionHourlyRate: partition.hourlyRate,
        );
    if (!context.mounted) {
      return;
    }
    final request = await showBlurredBottomSheet<StartSessionRequest>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => StartSessionSheet(
        partitionId: partition.id,
        effectiveRate: rate,
      ),
    );
    if (request == null || !context.mounted) {
      return;
    }
    final result = await ref.read(sessionActionsProvider.notifier).start(
          partitionId: partition.id,
          sessionType: request.sessionType,
          players: request.players,
          fixedMinutes: request.fixedMinutes,
          fixedAmount: request.fixedAmount,
          customerName: request.customerName,
        );
    if (!context.mounted) {
      return;
    }
    if (!result.success) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
            SnackBar(content: Text(result.message ?? 'تعذّر البدء')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partition = item.partition;

    return StaggeredListView(
      itemCount: 1,
      itemBuilder: (context, index) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: GlassCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: <Widget>[
                const Icon(
                  Icons.play_circle_outline,
                  size: 46,
                  color: AppColors.accent,
                ),
                const SizedBox(height: 14),
                const Text(
                  'لا توجد جلسة على هذه الوحدة',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  partition.status.description,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    GradientButton(
                      compact: true,
                      onPressed: partition.status == PartitionStatus.available
                          ? () => _start(context, ref)
                          : null,
                      icon: Icons.play_arrow_rounded,
                      child: const Text('بدء جلسة'),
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

/// شريحة "انتهت المدة" — تظهر عندما تنتهي المدة المحددة للجلسة الثابتة.
class _FixedTimeEndedBanner extends StatelessWidget {
  const _FixedTimeEndedBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withOpacity(0.45)),
      ),
      child: const Row(
        children: <Widget>[
          Icon(Icons.timer_off_outlined, size: 20, color: AppColors.warning),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'انتهت المدة المحددة للجلسة — الحساب وقف عند هذا الحد، ولا يمكن إضافة أصناف جديدة. أنهِ الجلسة وادفع لتحرير الوحدة.',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveBody extends ConsumerWidget {
  const _ActiveBody({required this.item});

  final LivePartitionState item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = item.session!;
    final paused = session.status == SessionStatus.paused;
    final timeEnded = item.fixedTimeEnded;

    final sections = <Widget>[
      GlassCard(
        padding: const EdgeInsets.all(22),
        glow: true,
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  paused ? 'العدّاد متوقف' : 'العدّاد يعمل',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    session.sessionType.label,
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                DurationText.clock(item.elapsed),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 46,
                  fontWeight: FontWeight.w800,
                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'المدة المستحقة: ${DurationText.short(item.elapsed)}',
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12.5),
            ),
            if (session.fixedMinutes != null) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'المدة المحددة: ${session.fixedMinutes} دقيقة — الحساب لا يزيد بعدها.',
                style: const TextStyle(
                  color: AppColors.textDisabled,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 14),
      GlassCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: <Widget>[
            _AmountRow(
              label: 'مبلغ اللعب',
              value: item.playAmount,
              color: AppColors.textPrimary,
            ),
            const SizedBox(height: 10),
            _AmountRow(
              label: 'الطلبات',
              value: item.extrasAmount,
              color: AppColors.textPrimary,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1),
            ),
            _AmountRow(
              label: 'الإجمالي الحالي',
              value: item.totalAmount,
              color: AppColors.accent,
              large: true,
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Row(
        children: <Widget>[
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () =>
                  ref.read(sessionActionsProvider.notifier).pause(session.id),
              icon: const Icon(Icons.pause, size: 18),
              label: const Text('إيقاف'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () =>
                  ref.read(sessionActionsProvider.notifier).resume(session.id),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('استكمال'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Row(
        children: <Widget>[
          Expanded(
            child: FilledButton.icon(
              onPressed: timeEnded
                  ? null
                  : () => showBlurredBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (_) => MenuSheet(sessionId: session.id),
                      ),
              icon: const Icon(Icons.restaurant_menu, size: 19),
              label: const Text('إضافة من المنيو'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CheckoutScreen(sessionId: session.id),
                ),
              ),
              icon: const Icon(Icons.receipt_long_outlined, size: 19),
              label: const Text('إنهاء'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 18),
      const SectionHeader(title: 'طلبات الجلسة'),
      _OrderList(sessionId: session.id),
    ];

    if (timeEnded) {
      sections.insert(
        1,
        const Padding(
          padding: EdgeInsets.only(bottom: 14),
          child: _FixedTimeEndedBanner(),
        ),
      );
    }

    return StaggeredListView(
      itemCount: sections.length,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      itemBuilder: (context, index) => sections[index],
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({
    required this.label,
    required this.value,
    required this.color,
    this.large = false,
  });

  final String label;
  final int value;
  final Color color;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            color: large ? AppColors.textPrimary : AppColors.textSecondary,
            fontSize: large ? 15 : 13.5,
            fontWeight: large ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        const Spacer(),
        Text(
          Money.format(value),
          style: TextStyle(
            color: color,
            fontSize: large ? 22 : 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _OrderList extends ConsumerWidget {
  const _OrderList({required this.sessionId});

  final int sessionId;

  /// حذف ناعم لسطر الطلب: سبب إلزامي + تدقيق (W-40) — بلا موافقة أدمن
  /// قبل نهاية الجلسة؛ موافقة الأدمن محفوظة لتصحيحات ما بعد الدفع فقط.
  Future<void> _remove(
      BuildContext context, WidgetRef ref, OrderItem item) async {
    final request = await showBlurredDialog<DeletionRequest>(
      context: context,
      builder: (_) => const DeletionReasonDialog(
        title: 'حذف الصنف من الطلب',
        description:
            'الصنف ينزل من إجمالي الفاتورة ويبقى في سجل الجلسة مع سبب الحذف.',
        requireAdminApproval: false,
        confirmLabel: 'حذف الصنف',
      ),
    );
    if (request == null) {
      return;
    }
    final actorId = ref.read(authControllerProvider).valueOrNull?.user?.id;
    if (actorId == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا يوجد مستخدم نشط')),
        );
      }
      return;
    }
    final database = ref.read(appDatabaseProvider).database;
    await database.transaction((txn) async {
      await ref.read(orderRepositoryProvider).softRemove(
            item.id,
            reason: request.reason,
            removedByUserId: actorId,
            executor: txn,
          );
      await ref.read(auditServiceProvider).record(
            action: 'حذف صنف من طلب',
            actorUserId: actorId,
            entityType: 'order_item',
            entityId: item.id,
            details:
                '${item.quantity} × ${item.productName} — السبب: ${request.reason}',
            beforeJson: <String, Object?>{
              'quantity': item.quantity,
              'line_total_piasters': item.lineTotal,
            },
            afterJson: const <String, Object?>{'status': 'removed'},
            executor: txn,
          );
    });
    await ref.read(liveSessionsProvider.notifier).reload();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(orderRepositoryProvider);

    return FutureBuilder<List<OrderItem>>(
      future: repository.listForSession(sessionId),
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <OrderItem>[];
        if (items.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Text(
              'لا توجد طلبات على هذه الجلسة بعد.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textDisabled, fontSize: 13),
            ),
          );
        }
        return Column(
          children: <Widget>[
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          '${item.quantity} × ${item.productName}',
                          style: TextStyle(
                            color: item.isRemoved
                                ? AppColors.textDisabled
                                : AppColors.textPrimary,
                            fontSize: 13.5,
                            decoration: item.isRemoved
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      Text(
                        Money.format(item.lineTotal),
                        style: TextStyle(
                          color: item.isRemoved
                              ? AppColors.textDisabled
                              : AppColors.accent,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (item.isRemoved)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            'محذوف',
                            style: TextStyle(
                              color: AppColors.danger,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      else
                        IconButton(
                          tooltip: 'حذف الصنف',
                          onPressed: () => _remove(context, ref, item),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          color: AppColors.danger,
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
