import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/date_time_format.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/staggered_list.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/models/audit_entry.dart';
import '../../data/models/order_item.dart';
import '../../data/models/user.dart';
import '../../providers.dart';
import '../checkout/invoice_receipt.dart';
import '../partitions/partition_detail_screen.dart';
import 'employee_activity_controller.dart';

/// تبويب «نشاط الموظفين» داخل السجلات — فلترة بالموظف والفترة،
/// وكل صف بتاريخه ووقته، والتعديلات قبل ← بعد (AC9).
class EmployeeActivityTab extends ConsumerWidget {
  const EmployeeActivityTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(employeeActivityProvider);

    return activity.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => EmptyState(
        icon: Icons.error_outline,
        title: 'تعذّر تحميل النشاط',
        message: error.toString(),
      ),
      data: (state) => _Content(state: state),
    );
  }
}

class _Content extends ConsumerWidget {
  const _Content({required this.state});

  final EmployeeActivityState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = <Widget>[
      if (!state.isSelfOnly) _EmployeeChips(state: state),
      const SizedBox(height: 12),
      _PeriodSelector(state: state),
      if (state.period == ActivityPeriod.day) ...<Widget>[
        const SizedBox(height: 10),
        _DayPicker(state: state),
      ],
      const SizedBox(height: 12),
      Text(
        '${state.totalCount} إجراء في الفترة',
        style: const TextStyle(
          color: AppColors.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 10),
      if (state.loading)
        const Center(child: CircularProgressIndicator())
      else if (state.entries.isEmpty)
        const EmptyState(
          icon: Icons.history,
          title: 'لا توجد أنشطة في الفترة دي',
          message: 'جرّب فترة أوسع أو موظفًا آخر.',
        )
      else
        _EntriesList(state: state),
      if (state.hasMore) ...<Widget>[
        const SizedBox(height: 12),
        Center(
          child: OutlinedButton(
            onPressed: () => ref
                .read(employeeActivityProvider.notifier)
                .loadMore(),
            child: const Text('عرض المزيد'),
          ),
        ),
      ],
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: sections,
      ),
    );
  }
}

class _EmployeeChips extends ConsumerWidget {
  const _EmployeeChips({required this.state});

  final EmployeeActivityState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(employeeActivityProvider.notifier);
    final chips = <Widget>[
      _Chip(
        label: 'الكل',
        selected: state.selectedEmployeeId == null,
        onTap: () => controller.selectEmployee(null),
      ),
      for (final user in state.activeEmployees)
        _EmployeeChip(
          user: user,
          selected: state.selectedEmployeeId == user.id,
          onTap: () => controller.selectEmployee(user.id),
        ),
    ];
    if (state.formerEmployees.isNotEmpty) {
      chips.add(
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Text(
            'موظفون سابقون:',
            style: TextStyle(
              color: AppColors.textDisabled,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
      for (final user in state.formerEmployees) {
        chips.add(
          _EmployeeChip(
            user: user,
            selected: state.selectedEmployeeId == user.id,
            onTap: () => controller.selectEmployee(user.id),
          ),
        );
      }
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: chips),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _EmployeeChip extends StatelessWidget {
  const _EmployeeChip({
    required this.user,
    required this.selected,
    required this.onTap,
  });

  final User user;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: ChoiceChip(
        avatar: UserAvatar(
          photoPath: user.photoPath,
          displayName: user.displayName,
          radius: 11,
          fontSize: 10,
        ),
        label: Text(
          user.displayName.isEmpty ? user.username : user.displayName,
        ),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _PeriodSelector extends ConsumerWidget {
  const _PeriodSelector({required this.state});

  final EmployeeActivityState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(employeeActivityProvider.notifier);
    return SegmentedButton<ActivityPeriod>(
      segments: <ButtonSegment<ActivityPeriod>>[
        for (final period in ActivityPeriod.values)
          ButtonSegment<ActivityPeriod>(
            value: period,
            label: Text(period.label),
          ),
      ],
      selected: <ActivityPeriod>{state.period},
      onSelectionChanged: (selected) =>
          controller.selectPeriod(selected.first),
    );
  }
}

class _DayPicker extends ConsumerWidget {
  const _DayPicker({required this.state});

  final EmployeeActivityState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(employeeActivityProvider.notifier);
    final today = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    final yesterday = today.subtract(const Duration(days: 1));
    final dayBefore = today.subtract(const Duration(days: 2));

    Future<void> pickAnyDay() async {
      final picked = await showDatePicker(
        context: context,
        initialDate: state.selectedDay,
        firstDate: DateTime(2024),
        lastDate: today,
      );
      if (picked != null) {
        await controller.selectDay(picked);
      }
    }

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        _Chip(
          label: 'النهاردة',
          selected: state.selectedDay == today,
          onTap: () => controller.selectDay(today),
        ),
        _Chip(
          label: 'امبارح',
          selected: state.selectedDay == yesterday,
          onTap: () => controller.selectDay(yesterday),
        ),
        _Chip(
          label: 'أول امبارح',
          selected: state.selectedDay == dayBefore,
          onTap: () => controller.selectDay(dayBefore),
        ),
        ActionChip(
          avatar: const Icon(Icons.calendar_month_outlined, size: 16),
          label: Text(
            state.selectedDay == today ||
                    state.selectedDay == yesterday ||
                    state.selectedDay == dayBefore
                ? 'اختر يوم'
                : formatDate(state.selectedDay),
          ),
          onPressed: pickAnyDay,
        ),
      ],
    );
  }
}

class _EntriesList extends StatelessWidget {
  const _EntriesList({required this.state});

  final EmployeeActivityState state;

  @override
  Widget build(BuildContext context) {
    final widgets = <Widget>[];
    String? lastDay;
    for (var index = 0; index < state.entries.length; index++) {
      final entry = state.entries[index];
      final day = formatDate(entry.createdAt);
      if (day != lastDay) {
        lastDay = day;
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Text(
              day,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );
      }
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: _EntryRow(entry: entry, employees: state.employees),
        ),
      );
    }
    return StaggeredListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: widgets.length,
      itemBuilder: (context, index) => widgets[index],
    );
  }
}

class _EntryRow extends ConsumerWidget {
  const _EntryRow({required this.entry, required this.employees});

  final AuditEntry entry;
  final List<User> employees;

  User? get _actorUser {
    final id = entry.actorUserId;
    if (id == null) {
      return null;
    }
    for (final user in employees) {
      if (user.id == id) {
        return user;
      }
    }
    return null;
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    if (entry.entityType == 'session' && entry.entityId != null) {
      final session = await ref
          .read(sessionRepositoryProvider)
          .findById(entry.entityId!);
      if (!context.mounted) {
        return;
      }
      if (session == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('السجل غير موجود')),
        );
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              PartitionDetailScreen(partitionId: session.partitionId),
        ),
      );
      return;
    }
    if (entry.entityType == 'invoice' && entry.entityId != null) {
      final invoice = await ref
          .read(invoiceRepositoryProvider)
          .findById(entry.entityId!);
      if (!context.mounted) {
        return;
      }
      if (invoice == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('السجل غير موجود')),
        );
        return;
      }
      final items = invoice.sessionId == null
          ? const <OrderItem>[]
          : await ref
              .read(orderRepositoryProvider)
              .listForSession(invoice.sessionId!);
      final shopName = (await ref
              .read(settingsRepositoryProvider)
              .loadAppSettings())
          .shopName;
      if (!context.mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: InvoiceReceipt(
                invoice: invoice,
                items: items,
                shopName: shopName,
              ),
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actor = _actorUser;
    final tappable =
        entry.entityType == 'session' || entry.entityType == 'invoice';
    final beforeAfter = _beforeAfterLine(entry);
    return GlassCard(
      onTap: tappable ? () => _open(context, ref) : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              UserAvatar(
                photoPath: actor?.photoPath,
                displayName: entry.actor,
                radius: 14,
                fontSize: 12,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.action,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                formatDateTime(entry.createdAt),
                style: const TextStyle(
                  color: AppColors.textDisabled,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${entry.actor} — ${entry.details ?? ''}'.trim(),
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
          if (beforeAfter != null) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              beforeAfter,
              style: const TextStyle(
                color: AppColors.accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// سطر قبل ← بعد للتعديلات — المبالغ بالجنيه للعرض.
  static String? _beforeAfterLine(AuditEntry entry) {
    final before = entry.beforeJson;
    final after = entry.afterJson;
    if (before == null && after == null) {
      return null;
    }
    final keys = <String>{...?before?.keys, ...?after?.keys};
    if (keys.isEmpty) {
      return null;
    }
    final parts = <String>[];
    for (final key in keys) {
      final oldValue = before?[key];
      final newValue = after?[key];
      final label = _labelOf(key);
      final oldText = oldValue == null ? null : _valueText(key, oldValue);
      final newText = newValue == null ? null : _valueText(key, newValue);
      if (oldText != null && newText != null) {
        parts.add('$label: $oldText ← $newText');
      } else if (newText != null) {
        parts.add('$label: تم التعيين إلى $newText');
      }
    }
    return parts.isEmpty ? null : parts.join(' • ');
  }

  static String _labelOf(String key) => switch (key) {
        'discount_piasters' => 'الخصم',
        'additional_piasters' => 'الإضافات',
        'quantity' => 'الكمية',
        'line_total_piasters' => 'إجمالي السطر',
        'display_name' => 'الاسم',
        'status' => 'الحالة',
        'sale_price_piasters' => 'سعر البيع',
        'base_rate_piasters' => 'سعر الساعة',
        'min_amount_piasters' => 'الحد الأدنى',
        _ => key,
      };

  static String _valueText(String key, Object? value) {
    if (value is num && key.endsWith('_piasters')) {
      return Money.format(value.toInt());
    }
    return '$value';
  }
}
