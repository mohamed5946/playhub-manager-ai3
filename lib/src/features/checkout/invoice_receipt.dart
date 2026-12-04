import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/models/invoice.dart';
import '../../data/models/order_item.dart';
import '../../data/models/payment_method.dart';

/// عرض الفاتورة بعد إصدارها — كل المبالغ بالأقروش.
class InvoiceReceipt extends StatelessWidget {
  const InvoiceReceipt({
    super.key,
    required this.invoice,
    required this.items,
    required this.shopName,
    this.partitionName,
    this.durationMinutes,
  });

  final Invoice invoice;
  final List<OrderItem> items;
  final String shopName;
  final String? partitionName;
  final int? durationMinutes;

  @override
  Widget build(BuildContext context) {
    final shownDuration = durationMinutes ?? invoice.durationMinutes;
    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      shopName,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'فاتورة رقم ${invoice.invoiceNumber}',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                    if (invoice.customerName != null ||
                        invoice.customerMobile != null)
                      Text(
                        <String>[
                          if (invoice.customerName != null)
                            'العميل: ${invoice.customerName}',
                          if (invoice.customerMobile != null)
                            invoice.customerMobile!,
                        ].join(' • '),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.accent.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  invoice.paymentMethod.label,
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
          if (partitionName != null || shownDuration != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                <String>[
                  if (partitionName != null) 'الوحدة: $partitionName',
                  if (shownDuration != null) 'المدة: $shownDuration دقيقة',
                ].join(' • '),
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12.5),
              ),
            ),
          const Divider(height: 22),
          if (items.isNotEmpty) ...<Widget>[
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '${item.quantity} × ${item.productName}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Text(
                      Money.format(item.lineTotal),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 18),
          ],
          if (invoice.overtimeAmountPiasters > 0) ...<Widget>[
            _Row(label: 'السعر الأساسي', value: invoice.basePlayAmount),
            const SizedBox(height: 6),
            if (invoice.overtimeCharged)
              _Row(
                label:
                    'الوقت الإضافي (${invoice.overtimeMinutes} دقيقة) — تم التحصيل',
                value: invoice.overtimeAmountPiasters,
                color: AppColors.warning,
              )
            else
              _Row(
                label:
                    'الوقت الإضافي (${invoice.overtimeMinutes} دقيقة) — معفى من ${Money.format(invoice.overtimeAmountPiasters)}',
                value: 0,
                color: AppColors.warning,
              ),
          ] else ...<Widget>[
            _Row(label: 'مبلغ اللعب', value: invoice.playAmount),
          ],
          const SizedBox(height: 6),
          _Row(label: 'الطلبات', value: invoice.extrasAmount),
          if (invoice.loyaltyDiscountPiasters > 0) ...<Widget>[
            const SizedBox(height: 6),
            _Row(
              label: 'خصم الولاء',
              value: -invoice.loyaltyDiscountPiasters,
              color: AppColors.warning,
            ),
          ],
          if (invoice.discountAmount > 0) ...<Widget>[
            const SizedBox(height: 6),
            _Row(
              label: invoice.discountReason == null
                  ? 'الخصم'
                  : 'الخصم — ${invoice.discountReason}',
              value: -invoice.discountAmount,
              color: AppColors.warning,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1),
          ),
          _Row(
            label: 'الإجمالي',
            value: invoice.totalAmount,
            large: true,
            color: AppColors.accent,
          ),
          if (invoice.remainingAmount > 0) ...<Widget>[
            const SizedBox(height: 8),
            _Row(
              label: 'المدفوع',
              value: invoice.paidAmount,
              small: true,
            ),
            const SizedBox(height: 4),
            _Row(
              label: 'المتبقي',
              value: invoice.remainingAmount,
              small: true,
              color: AppColors.danger,
            ),
          ],
          if (invoice.tenderedAmount != null &&
              invoice.tenderedAmount! > invoice.totalAmount) ...<Widget>[
            const SizedBox(height: 8),
            _Row(
              label: 'المدفوع',
              value: invoice.tenderedAmount!,
              small: true,
            ),
            const SizedBox(height: 4),
            _Row(
              label: 'الباقي للعميل',
              value: invoice.changeDue,
              small: true,
              color: AppColors.success,
            ),
          ],
          if (invoice.paymentMethod == PaymentMethod.mixed ||
              invoice.paymentMethod == PaymentMethod.cash) ...<Widget>[
            const SizedBox(height: 8),
            _Row(
              label: 'المدفوع نقديًا',
              value: invoice.cashAmount,
              small: true,
            ),
          ],
          if (invoice.paymentMethod == PaymentMethod.mixed ||
              invoice.paymentMethod == PaymentMethod.electronic) ...<Widget>[
            const SizedBox(height: 4),
            _Row(
              label: 'المدفوع إلكترونيًا',
              value: invoice.electronicAmount,
              small: true,
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    this.color = AppColors.textPrimary,
    this.large = false,
    this.small = false,
  });

  final String label;
  final int value;
  final Color color;
  final bool large;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          label,
          style: TextStyle(
            color: large ? AppColors.textPrimary : AppColors.textSecondary,
            fontSize: large ? 15 : (small ? 12 : 13.5),
            fontWeight: large ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        const Spacer(),
        Text(
          Money.format(value),
          style: TextStyle(
            color: color,
            fontSize: large ? 22 : (small ? 12.5 : 14),
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
