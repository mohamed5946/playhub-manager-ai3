import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import 'dashboard_controller.dart';

/// بطاقة «آخر العمليات» — أحدث 3 عمليات (جلسات/طلبات) بالمبلغ والتاريخ.
/// كل سجل حقيقي من قاعدة البيانات، بأرقام غربية.
class RecentOperationsCard extends StatelessWidget {
  const RecentOperationsCard({super.key, required this.operations});

  final List<RecentOperation> operations;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'آخر العمليات',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          if (operations.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'لا توجد عمليات بعد.',
                  style: TextStyle(
                    color: AppColors.textDisabled,
                    fontSize: 13,
                  ),
                ),
              ),
            )
          else
            for (var i = 0; i < operations.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: 10),
              _OperationRow(operation: operations[i]),
            ],
        ],
      ),
    );
  }
}

class _OperationRow extends StatelessWidget {
  const _OperationRow({required this.operation});

  final RecentOperation operation;

  @override
  Widget build(BuildContext context) {
    final icon = operation.isOrder
        ? Icons.shopping_bag_outlined
        : Icons.sports_esports;
    final tint = operation.isOrder ? AppColors.warning : AppColors.accent;
    final time =
        '${operation.createdAt.hour.toString().padLeft(2, '0')}:${operation.createdAt.minute.toString().padLeft(2, '0')}';
    return Row(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: tint.withOpacity(0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: tint),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                operation.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                time,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        Text(
          Money.format(operation.amount),
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
