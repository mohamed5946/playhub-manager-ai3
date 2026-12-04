import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/blurred_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/staggered_list.dart';
import '../../data/models/order_item.dart';
import '../../data/models/product.dart';
import '../../data/models/product_category.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import '../partitions/live_partition_state.dart';
import '../partitions/live_sessions_controller.dart';
import '../shared/deletion_reason_dialog.dart';
import 'products_controller.dart';

/// إضافة من المنيو — المنيو مقسم بالتصنيفات، والطلبات تدخل فاتورة الجلسة.
class MenuSheet extends ConsumerStatefulWidget {
  const MenuSheet({super.key, required this.sessionId});

  final int sessionId;

  @override
  ConsumerState<MenuSheet> createState() => _MenuSheetState();
}

class _MenuSheetState extends ConsumerState<MenuSheet> {
  List<OrderItem> _items = <OrderItem>[];

  bool _loadingItems = true;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    final items = await ref
        .read(orderRepositoryProvider)
        .listForSession(widget.sessionId);
    if (!mounted) {
      return;
    }
    setState(() {
      _items = items;
      _loadingItems = false;
    });
  }

  /// هل انتهت المدة المحددة للجلسة الثابتة؟ عندها يُمنع إضافة أصناف جديدة.
  bool get _timeEnded {
    final live = ref.watch(liveSessionsProvider).valueOrNull ??
        const <LivePartitionState>[];
    for (final item in live) {
      if (item.session?.id == widget.sessionId) {
        return item.fixedTimeEnded;
      }
    }
    return false;
  }

  Future<void> _add(Product product) async {
    if (_timeEnded) {
      _showMessage('انتهت المدة المحددة للجلسة — لا يمكن إضافة أصناف جديدة.',
          type: AppToastType.warning);
      return;
    }
    final actorId = ref.read(authControllerProvider).valueOrNull?.user?.id;
    if (actorId == null) {
      _showMessage('لا يوجد مستخدم نشط', type: AppToastType.error);
      return;
    }
    final before = _items
        .where((item) => item.productId == product.id && !item.isRemoved)
        .firstOrNull;
    final orderRepository = ref.read(orderRepositoryProvider);
    final database = ref.read(appDatabaseProvider).database;
    await database.transaction((txn) async {
      final itemId = await orderRepository.addItem(
        sessionId: widget.sessionId,
        product: product,
        quantity: 1,
        addedByUserId: actorId,
        executor: txn,
      );
      // القيم بعد الإضافة محسوبة حسابيًا — نفس منطق الدمج في addItem.
      final afterQuantity = (before?.quantity ?? 0) + 1;
      await ref.read(auditServiceProvider).record(
            action: 'إضافة عنصر طلب',
            actorUserId: actorId,
            entityType: 'order_item',
            entityId: itemId,
            details:
                'الجلسة: ${widget.sessionId} — ${product.name} × $afterQuantity',
            beforeJson: before == null
                ? null
                : <String, Object?>{
                    'quantity': before.quantity,
                    'line_total_piasters': before.lineTotal,
                  },
            afterJson: <String, Object?>{
              'quantity': afterQuantity,
              'line_total_piasters': product.salePrice * afterQuantity,
            },
            executor: txn,
          );
    });
    await _loadItems();
    await ref.read(liveSessionsProvider.notifier).reload();
  }

  Future<void> _changeQuantity(OrderItem item, int delta) async {
    final next = item.quantity + delta;
    if (next < 1) {
      await _remove(item);
      return;
    }
    final actorId = ref.read(authControllerProvider).valueOrNull?.user?.id;
    final database = ref.read(appDatabaseProvider).database;
    await database.transaction((txn) async {
      await ref.read(orderRepositoryProvider).updateQuantity(
            item.id,
            next,
            executor: txn,
          );
      await ref.read(auditServiceProvider).record(
            action: 'تعديل كمية عنصر',
            actorUserId: actorId,
            entityType: 'order_item',
            entityId: item.id,
            details:
                'الجلسة: ${widget.sessionId} — ${item.productName}: ${item.quantity} ← $next',
            beforeJson: <String, Object?>{
              'quantity': item.quantity,
              'line_total_piasters': item.lineTotal,
            },
            afterJson: <String, Object?>{
              'quantity': next,
              'line_total_piasters': item.unitPrice * next,
            },
            executor: txn,
          );
    });
    await _loadItems();
    await ref.read(liveSessionsProvider.notifier).reload();
  }

  /// حذف ناعم لسطر الطلب: سبب إلزامي + تدقيق (W-40) — بلا موافقة أدمن
  /// قبل نهاية الجلسة؛ موافقة الأدمن محفوظة لتصحيحات ما بعد الدفع فقط.
  Future<void> _remove(OrderItem item) async {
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
      _showMessage('لا يوجد مستخدم نشط', type: AppToastType.error);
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
                'الجلسة: ${widget.sessionId} — ${item.quantity} × ${item.productName} — السبب: ${request.reason}',
            beforeJson: <String, Object?>{
              'quantity': item.quantity,
              'line_total_piasters': item.lineTotal,
            },
            afterJson: const <String, Object?>{'status': 'removed'},
            executor: txn,
          );
    });
    await _loadItems();
    await ref.read(liveSessionsProvider.notifier).reload();
  }

  void _showMessage(String message, {AppToastType type = AppToastType.info}) {
    showToast(context, message, type: type);
  }

  int get _total => _items
      .where((item) => !item.isRemoved)
      .fold<int>(0, (sum, item) => sum + item.lineTotal);

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);
    final timeEnded = _timeEnded;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
            border: Border(top: BorderSide(color: AppColors.outline)),
          ),
          child: Column(
            children: <Widget>[
              Container(
                width: 46,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.outline,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: <Widget>[
                    Icon(Icons.restaurant_menu,
                        size: 20, color: AppColors.accent),
                    SizedBox(width: 10),
                    Text(
                      'إضافة من المنيو',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              if (timeEnded)
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: _TimeEndedBanner(),
                ),
              Expanded(
                child: products.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => EmptyState(
                    icon: Icons.error_outline,
                    title: 'تعذّر تحميل المنيو',
                    message: error.toString(),
                  ),
                  data: (all) {
                    final list = all
                        .where(
                            (product) => product.isActive && !product.isRemoved)
                        .toList();
                    if (list.isEmpty) {
                      return const EmptyState(
                        icon: Icons.no_meals_outlined,
                        title: 'المنيو فارغ',
                        message:
                            'الأدمن يضيف المنتجات والأسعار من تبويب المنتجات في الإعدادات.',
                      );
                    }
                    return _MenuList(
                      products: list,
                      scrollController: scrollController,
                      enabled: !timeEnded,
                      onAdd: _add,
                    );
                  },
                ),
              ),
              _Cart(
                items: _items,
                total: _total,
                loading: _loadingItems,
                onChange: _changeQuantity,
                onRemove: _remove,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// شريحة "انتهت المدة" — تظهر عندما المدة المحددة للجلسة الثابتة تنتهي.
class _TimeEndedBanner extends StatelessWidget {
  const _TimeEndedBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.warning.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withOpacity(0.45)),
      ),
      child: const Row(
        children: <Widget>[
          Icon(Icons.timer_off_outlined, size: 19, color: AppColors.warning),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'انتهت المدة المحددة للجلسة — لا يمكن إضافة أصناف جديدة. أنهِ الجلسة وادفع لتحرير الوحدة.',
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

/// عنصر واحد داخل قائمة المنيو — تصنيف أو صنف.
class _MenuEntry {
  const _MenuEntry.header(this.category)
      : product = null,
        order = 0;

  const _MenuEntry.item(this.product, this.order) : category = null;

  final ProductCategory? category;
  final Product? product;

  /// ترتيب الصنف داخل الحركة المتدرجة.
  final int order;
}

class _MenuList extends StatelessWidget {
  const _MenuList({
    required this.products,
    required this.scrollController,
    required this.onAdd,
    this.enabled = true,
  });

  final List<Product> products;
  final ScrollController scrollController;
  final ValueChanged<Product> onAdd;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final grouped = <ProductCategory, List<Product>>{};
    for (final product in products) {
      grouped.putIfAbsent(product.category, () => <Product>[]).add(product);
    }

    final entries = <_MenuEntry>[];
    var order = 0;
    for (final category in ProductCategory.values) {
      final items = grouped[category];
      if (items == null || items.isEmpty) {
        continue;
      }
      entries.add(_MenuEntry.header(category));
      for (final product in items) {
        entries.add(_MenuEntry.item(product, order++));
      }
    }

    return StaggeredListView(
      controller: scrollController,
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final category = entry.category;
        if (category != null) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: <Widget>[
                Icon(
                  switch (category) {
                    ProductCategory.hotDrinks => Icons.local_cafe_outlined,
                    ProductCategory.coldDrinks => Icons.ac_unit_outlined,
                    ProductCategory.foods => Icons.lunch_dining_outlined,
                    ProductCategory.snacks => Icons.cookie_outlined,
                  },
                  size: 17,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 8),
                Text(
                  category.label,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          );
        }
        final product = entry.product!;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: _ProductTile(
            product: product,
            enabled: enabled,
            onAdd: () => onAdd(product),
          ),
        );
      },
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.onAdd,
    this.enabled = true,
  });

  final Product product;
  final VoidCallback onAdd;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: enabled ? onAdd : null,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              product.name,
              style: TextStyle(
                color: enabled ? AppColors.textPrimary : AppColors.textDisabled,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            Money.format(product.salePrice),
            style: TextStyle(
              color: enabled ? AppColors.accent : AppColors.textDisabled,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: enabled
                  ? AppColors.primary.withOpacity(0.18)
                  : AppColors.surfaceHighest,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              Icons.add,
              size: 17,
              color: enabled ? AppColors.accent : AppColors.textDisabled,
            ),
          ),
        ],
      ),
    );
  }
}

class _Cart extends StatelessWidget {
  const _Cart({
    required this.items,
    required this.total,
    required this.loading,
    required this.onChange,
    required this.onRemove,
  });

  final List<OrderItem> items;
  final int total;
  final bool loading;
  final Future<void> Function(OrderItem item, int delta) onChange;
  final Future<void> Function(OrderItem item) onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceElevated,
        border: Border(top: BorderSide(color: AppColors.outline)),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Text(
                'طلبات الجلسة',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                Money.format(total),
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          if (items.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 148),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '${item.quantity} × ${item.productName}',
                            style: TextStyle(
                              color: item.isRemoved
                                  ? AppColors.textDisabled
                                  : AppColors.textSecondary,
                              fontSize: 13,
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
                                : AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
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
                        else ...<Widget>[
                          IconButton(
                            onPressed: () => onChange(item, -1),
                            icon: const Icon(Icons.remove_circle_outline,
                                size: 17),
                            color: AppColors.textSecondary,
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          IconButton(
                            onPressed: () => onChange(item, 1),
                            icon:
                                const Icon(Icons.add_circle_outline, size: 17),
                            color: AppColors.accent,
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                          IconButton(
                            onPressed: () => onRemove(item),
                            icon: const Icon(Icons.delete_outline, size: 17),
                            color: AppColors.danger,
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
