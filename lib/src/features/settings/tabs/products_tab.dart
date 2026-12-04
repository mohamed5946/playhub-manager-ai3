import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/blurred_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/staggered_list.dart';
import '../../../data/models/product.dart';
import '../../../data/models/product_category.dart';
import '../../auth/auth_controller.dart';
import '../../menu/products_controller.dart';
import '../../shared/deletion_reason_dialog.dart';
import '../product_editor_dialog.dart';

/// تبويب المنتجات والأسعار — الأدمن وحده يضيف ويعدّل.
class ProductsTab extends ConsumerWidget {
  const ProductsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(productsProvider);

    return AppBackground(
      child: products.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => EmptyState(
          icon: Icons.error_outline,
          title: 'تعذّر تحميل المنتجات',
          message: error.toString(),
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.no_meals_outlined,
              title: 'لا توجد منتجات',
              message:
                  'أضف أصناف المنيو وأسعارها، أو ابدأ بقائمة جاهزة وتعدّل أسعارها بعدين.',
              action: FilledButton.icon(
                onPressed: () => _edit(context, ref, null),
                icon: const Icon(Icons.add, size: 19),
                label: const Text('إضافة منتج'),
              ),
            );
          }
          return _List(products: list);
        },
      ),
    );
  }
}

Future<void> _edit(
  BuildContext context,
  WidgetRef ref,
  Product? product,
) async {
  await showBlurredDialog<bool>(
    context: context,
    builder: (_) => ProductEditorDialog(existing: product),
  );
}

class _List extends ConsumerWidget {
  const _List({required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final grouped = <ProductCategory, List<Product>>{};
    for (final product in products) {
      grouped.putIfAbsent(product.category, () => <Product>[]).add(product);
    }

    final sections = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Row(
          children: <Widget>[
            FilledButton.icon(
              onPressed: () => _edit(context, ref, null),
              icon: const Icon(Icons.add, size: 19),
              label: const Text('إضافة منتج'),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final count = await ref
                    .read(productsProvider.notifier)
                    .loadStarterCatalog();
                if (!context.mounted) {
                  return;
                }
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                        content: Text('تمت إضافة $count صنف — عدّل الأسعار')),
                  );
              },
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: const Text('قائمة بداية'),
            ),
          ],
        ),
      ),
    ];

    for (final category in ProductCategory.values) {
      final items = grouped[category];
      if (items == null || items.isEmpty) {
        continue;
      }
      sections.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text(
            category.label,
            style: const TextStyle(
              color: AppColors.accent,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
      for (final product in items) {
        sections.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: _ProductRow(product: product),
          ),
        );
      }
    }

    return StaggeredListView(
      padding: const EdgeInsets.only(bottom: 110),
      itemCount: sections.length,
      itemBuilder: (context, index) => sections[index],
    );
  }
}

class _ProductRow extends ConsumerWidget {
  const _ProductRow({required this.product});

  final Product product;

  /// الأدمن لا يحتاج موافقة نفسه، والموظف يحتاج باسورد الأدمن.
  bool _requiresApproval(WidgetRef ref) {
    final role = ref.read(authControllerProvider).valueOrNull?.user?.role;
    return !(role?.canManageSettings ?? false);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final request = await showBlurredDialog<DeletionRequest>(
      context: context,
      builder: (_) => DeletionReasonDialog(
        title: 'حذف الصنف',
        description:
            'الصنف يختفي من البيع ويبقى في السجل مع سبب الحذف ومن حذّله.',
        requireAdminApproval: _requiresApproval(ref),
        confirmLabel: 'حذف الصنف',
      ),
    );
    if (request == null) {
      return;
    }
    await ref.read(productsProvider.notifier).remove(
          product,
          reason: request.reason,
          adminApproved: request.adminApproved,
        );
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('تم حذف الصنف — باقٍ في السجل مع السبب')),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final removed = product.isRemoved;
    final muted = removed || !product.isActive;

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      borderColor: removed ? AppColors.danger.withOpacity(0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      product.name,
                      style: TextStyle(
                        color: muted
                            ? AppColors.textDisabled
                            : AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        decoration: muted ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    if (product.purchasePrice != null)
                      Text(
                        'سعر الشراء: ${Money.format(product.purchasePrice!)}',
                        style: const TextStyle(
                          color: AppColors.textDisabled,
                          fontSize: 11.5,
                        ),
                      ),
                    if (removed)
                      Text(
                        'محذوف — السبب: ${product.removedReason ?? '—'}'
                        '${product.removedBy == null ? '' : ' (by ${product.removedBy})'}',
                        style: const TextStyle(
                          color: AppColors.danger,
                          fontSize: 11.5,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                Money.format(product.salePrice),
                style: TextStyle(
                  color: muted ? AppColors.textDisabled : AppColors.accent,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!removed)
                IconButton(
                  tooltip: 'تعديل',
                  onPressed: () => _edit(context, ref, product),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  color: AppColors.textSecondary,
                ),
              if (!removed)
                IconButton(
                  tooltip: product.isActive ? 'إيقاف' : 'إعادة تفعيل',
                  onPressed: () => ref
                      .read(productsProvider.notifier)
                      .setActive(product, !product.isActive),
                  icon: Icon(
                    product.isActive
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                    size: 19,
                  ),
                  color:
                      product.isActive ? AppColors.warning : AppColors.success,
                ),
              if (removed)
                IconButton(
                  tooltip: 'إعادة الصنف للخدمة',
                  onPressed: () =>
                      ref.read(productsProvider.notifier).restore(product),
                  icon: const Icon(Icons.restore_outlined, size: 19),
                  color: AppColors.success,
                )
              else
                IconButton(
                  tooltip: 'حذف',
                  onPressed: () => _delete(context, ref),
                  icon: const Icon(Icons.delete_outline, size: 19),
                  color: AppColors.danger,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
