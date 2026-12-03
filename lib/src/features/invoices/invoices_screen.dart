import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_list.dart';
import '../../data/models/invoice.dart';
import '../../data/models/order_item.dart';
import '../../providers.dart';
import '../checkout/invoice_receipt.dart';

/// شاشة الفواتير — كل الفواتير المكتملة، الأحدث أولًا.
/// الضغط على فاتورة يعرض إيصالها الكامل (لعب + طلبات + خصم + إجمالي).
class InvoicesScreen extends ConsumerWidget {
  const InvoicesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final invoicesAsync = ref.watch(_invoicesProvider);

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
          return StaggeredListView(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
            itemCount: invoices.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return const Padding(
                  padding: EdgeInsets.only(bottom: 14),
                  child: SectionHeader(
                    title: 'الفواتير',
                    icon: Icons.receipt_long_outlined,
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _InvoiceCard(invoice: invoices[index - 1]),
              );
            },
          );
        },
      ),
    );
  }
}

final _invoicesProvider = FutureProvider<List<Invoice>>(
  (Ref ref) => ref.watch(invoiceRepositoryProvider).listRecent(limit: 200),
);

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
    final container =
        ProviderScope.containerOf(context, listen: false);
    final items = invoice.sessionId == null
        ? const <OrderItem>[]
        : await container
            .read(orderRepositoryProvider)
            .listForSession(invoice.sessionId!);
    final shopName = (await container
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

  static String _formatDate(DateTime date) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    final hh = date.hour.toString().padLeft(2, '0');
    final min = date.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${date.year} $hh:$min';
  }
}
