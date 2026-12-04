import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/blurred_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/filter_dropdown.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_list.dart';
import '../../core/widgets/western_date_picker.dart';
import '../../data/models/invoice.dart';
import '../../data/models/order_item.dart';
import '../../providers.dart';
import '../checkout/invoice_receipt.dart';
import 'invoices_providers.dart';

/// فترة فلتر الفواتير — نوافذ متدحرجة تنتهي الآن، واليوم يوم تقويمي.
enum InvoicePeriod { day, week, month }

extension InvoicePeriodLabel on InvoicePeriod {
  String get label => switch (this) {
        InvoicePeriod.day => 'يوم',
        InvoicePeriod.week => 'أسبوع',
        InvoicePeriod.month => 'شهر',
      };
}

/// شاشة الفواتير — كل الفواتير المكتملة، الأحدث أولًا.
/// الضغط على فاتورة يعرض إيصالها الكامل (لعب + طلبات + خصم + إجمالي).
class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});

  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
  InvoicePeriod _period = InvoicePeriod.month;
  DateTime _selectedDay = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );

  static DateTime _startOfDay(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  bool _inPeriod(Invoice invoice) {
    final now = DateTime.now();
    final created = invoice.createdAt;
    switch (_period) {
      case InvoicePeriod.day:
        final from = _selectedDay;
        return !created.isBefore(from) &&
            created.isBefore(from.add(const Duration(days: 1)));
      case InvoicePeriod.week:
        return !created.isBefore(_startOfDay(now.subtract(const Duration(days: 6))));
      case InvoicePeriod.month:
        return !created
            .isBefore(_startOfDay(now.subtract(const Duration(days: 29))));
    }
  }

  Future<void> _pickDay() async {
    final today = _startOfDay(DateTime.now());
    final picked = await showWesternDatePicker(
      context: context,
      initialDate: _selectedDay,
      firstDate: DateTime(2024),
      lastDate: today,
    );
    if (picked != null) {
      setState(() => _selectedDay = _startOfDay(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoicesAsync = ref.watch(invoicesProvider);

    return AppBackground(
      child: invoicesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => EmptyState(
          icon: Icons.error_outline,
          title: 'تعذّر تحميل الفواتير',
          message: error.toString(),
        ),
        data: (invoices) {
          if (invoices.isEmpty) {
            return const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'لا توجد فواتير بعد',
              message: 'عند إنهاء أول جلسة ودفعها ستظهر فاتورتها هنا.',
            );
          }
          final filtered =
              invoices.where(_inPeriod).toList(growable: false);
          return Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 6),
                child: Row(
                  children: <Widget>[
                    const Expanded(
                      child: SectionHeader(
                        title: 'الفواتير',
                        icon: Icons.receipt_long_outlined,
                      ),
                    ),
                    FilterDropdown<InvoicePeriod>(
                      label: 'الفترة',
                      valueLabel: _period == InvoicePeriod.day
                          ? '${_period.label} ${_selectedDay.day}/${_selectedDay.month}/${_selectedDay.year}'
                          : _period.label,
                      currentValue: _period,
                      entries: <FilterEntry<InvoicePeriod>>[
                        for (final period in InvoicePeriod.values)
                          FilterEntry<InvoicePeriod>.item(
                            value: period,
                            label: period.label,
                          ),
                      ],
                      onSelected: (period) =>
                          setState(() => _period = period),
                    ),
                    if (_period == InvoicePeriod.day) ...<Widget>[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'اختر يوم',
                        onPressed: _pickDay,
                        icon: const Icon(
                          Icons.calendar_month_outlined,
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'لا توجد فواتير في هذه الفترة',
                        message: 'جرّب فترة أوسع.',
                      )
                    : StaggeredListView(
                        padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _InvoiceCard(invoice: filtered[index]),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InvoiceCard extends StatelessWidget {
  const _InvoiceCard({required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: () => _showReceipt(context),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.receipt_long_outlined,
              size: 18,
              color: AppColors.primaryLight,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'فاتورة ${invoice.invoiceNumber}',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatDate(invoice.createdAt)} • ${invoice.paymentMethod.label}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          Text(
            Money.format(invoice.totalAmount),
            style: const TextStyle(
              color: AppColors.accent,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 6),
          const Icon(
            Icons.chevron_left,
            size: 18,
            color: AppColors.textDisabled,
          ),
        ],
      ),
    );
  }

  Future<void> _showReceipt(BuildContext context) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final items = invoice.sessionId == null
        ? const <OrderItem>[]
        : await container
            .read(orderRepositoryProvider)
            .listForSession(invoice.sessionId!);
    final shopName = (await container
            .read(settingsRepositoryProvider)
            .loadAppSettings())
        .shopName;
    // الفواتير القديمة بلا مدة محفوظة — تُشتق من جلستها؛
    // الجلسة غائبة تعني لا سطر مدة.
    var duration = invoice.durationMinutes;
    if (duration == null && invoice.sessionId != null) {
      final session = await container
          .read(sessionRepositoryProvider)
          .findById(invoice.sessionId!);
      if (session != null) {
        duration = container
            .read(sessionRepositoryProvider)
            .liveCharge(session, now: session.endedAt ?? DateTime.now())
            .billedMinutes;
      }
    }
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
              durationMinutes: duration,
            ),
          ),
        ),
      ),
    );
  }

  static String _formatDate(DateTime date) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final hh = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${date.year} $hh:$min';
  }
}
