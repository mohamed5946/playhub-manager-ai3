import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/date_time_format.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/blurred_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/filter_dropdown.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/staggered_list.dart';
import '../../core/widgets/user_avatar.dart';
import '../../core/widgets/western_date_picker.dart';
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
      _Filters(state: state),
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

/// فلاتر النشاط — ثلاث قوائم منسدلة: الموظف والفترة واليوم.
/// اختيارات اليوم السريعة تعيش داخل قائمة اليوم نفسها.
class _Filters extends ConsumerWidget {
  const _Filters({required this.state});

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
      final picked = await showWesternDatePicker(
        context: context,
        initialDate: state.selectedDay,
        firstDate: DateTime(2024),
        lastDate: today,
      );
      if (picked != null) {
        await controller.selectDay(picked);
      }
    }

    String employeeLabel(int? id) {
      if (id == null) {
        return 'الكل';
      }
      for (final user in state.employees) {
        if (user.id == id) {
          return user.displayName.isEmpty ? user.username : user.displayName;
        }
      }
      return 'الكل';
    }

    String dayLabel(DateTime day) {
      if (day == today) {
        return 'النهاردة';
      }
      if (day == yesterday) {
        return 'امبارح';
      }
      if (day == dayBefore) {
        return 'أول امبارح';
      }
      return formatDate(day);
    }

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: <Widget>[
        if (!state.isSelfOnly)
          FilterDropdown<int?>(
            label: 'الموظف',
            valueLabel: employeeLabel(state.selectedEmployeeId),
            currentValue: state.selectedEmployeeId,
            entries: <FilterEntry<int?>>[
              const FilterEntry<int?>.item(value: null, label: 'الكل'),
              for (final user in state.activeEmployees)
                FilterEntry<int?>.item(
                  value: user.id,
                  label: user.displayName.isEmpty
                      ? user.username
                      : user.displayName,
                ),
              if (state.formerEmployees.isNotEmpty) ...<FilterEntry<int?>>[
                const FilterEntry<int?>.header('موظفون سابقون'),
                for (final user in state.formerEmployees)
                  FilterEntry<int?>.item(
                    value: user.id,
                    label: user.displayName.isEmpty
                        ? user.username
                        : user.displayName,
                  ),
              ],
            ],
            onSelected: (id) => controller.selectEmployee(id),
          ),
        FilterDropdown<ActivityPeriod>(
          label: 'الفترة',
          valueLabel: state.period.label,
          currentValue: state.period,
          entries: <FilterEntry<ActivityPeriod>>[
            for (final period in ActivityPeriod.values)
              FilterEntry<ActivityPeriod>.item(
                value: period,
                label: period.label,
              ),
          ],
          onSelected: (period) => controller.selectPeriod(period),
        ),
        if (state.period == ActivityPeriod.day)
          FilterDropdown<DateTime?>(
            label: 'اليوم',
            valueLabel: dayLabel(state.selectedDay),
            currentValue: state.selectedDay,
            entries: <FilterEntry<DateTime?>>[
              FilterEntry<DateTime?>.action(
                label: 'النهاردة',
                onTap: () => controller.selectDay(today),
              ),
              FilterEntry<DateTime?>.action(
                label: 'امبارح',
                onTap: () => controller.selectDay(yesterday),
              ),
              FilterEntry<DateTime?>.action(
                label: 'أول امبارح',
                onTap: () => controller.selectDay(dayBefore),
              ),
              const FilterEntry<DateTime?>.divider(),
              FilterEntry<DateTime?>.action(
                label: 'اختر يوم',
                icon: Icons.calendar_month_outlined,
                onTap: pickAnyDay,
              ),
            ],
            onSelected: (day) {
              if (day != null) {
                controller.selectDay(day);
              }
            },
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
        showToast(context, 'السجل غير موجود', type: AppToastType.error);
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
        showToast(context, 'السجل غير موجود', type: AppToastType.error);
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
      await showBlurredDialog<void>(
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
                durationMinutes: invoice.durationMinutes,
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
        'name' => 'الاسم',
        'status' => 'الحالة',
        'sale_price_piasters' => 'سعر البيع',
        'purchase_price_piasters' => 'سعر الشراء',
        'base_rate_piasters' => 'سعر الساعة',
        'base_hourly_rate_piasters' => 'سعر الساعة (فردي)',
        'multi_hourly_rate_piasters' => 'سعر الساعة (مالتي)',
        'hourly_rate_piasters' => 'سعر الساعة',
        'min_amount_piasters' => 'الحد الأدنى',
        'min_minutes' => 'الحد الأدنى للدقائق',
        'rounding_mode' => 'طريقة التقريب',
        'vip_multiplier' => 'معامل VIP',
        'total_amount_piasters' => 'الإجمالي',
        'play_amount_piasters' => 'مبلغ اللعب',
        'extras_amount_piasters' => 'الطلبات',
        'overtime_minutes' => 'دقائق إضافية',
        'overtime_amount_piasters' => 'مبلغ الوقت الإضافي',
        'overtime_charged' => 'تحصيل الوقت الإضافي',
        'loyalty_discount_piasters' => 'خصم الولاء',
        'loyalty_discount_percent' => 'نسبة خصم الولاء',
        'loyalty_discount_scope' => 'نطاق خصم الولاء',
        'customer_mobile' => 'جوال العميل',
        'device_type' => 'نوع الجهاز',
        'room_class' => 'صفة الغرفة',
        'category' => 'الفئة',
        'username' => 'اسم المستخدم',
        'role' => 'الدور',
        'is_active' => 'نشط',
        'is_removed' => 'محذوف',
        'must_change_password' => 'تغيير كلمة المرور',
        'pin_set' => 'الرقم السري',
        'auto_backup_enabled' => 'النسخ الاحتياطي التلقائي',
        'backup_retention_count' => 'عدد النسخ المحفوظة',
        'backup_folder_path' => 'مجلد النسخ الاحتياطي',
        'shop_name' => 'اسم المحل',
        'invoice_prefix' => 'بادئة الفواتير',
        _ => key,
      };

  static String _valueText(String key, Object? value) {
    if (value is num && key.endsWith('_piasters')) {
      return Money.format(value.toInt());
    }
    if (value is bool) {
      return value ? 'نعم' : 'لا';
    }
    return '$value';
  }
}
