import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/blurred_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_grid.dart';
import '../../data/models/order_item.dart';
import '../../data/models/product.dart';
import '../../data/models/product_category.dart';
import '../../data/models/user_role.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import '../menu/products_controller.dart';
import '../partitions/live_partition_state.dart';
import '../partitions/live_sessions_controller.dart';
import '../checkout/checkout_screen.dart';
import '../settings/product_editor_dialog.dart';
import '../settings/tabs/products_tab.dart';

/// شاشة المنتجات والمخزون — نمط نقطة البيع (POS):
/// شبكة منتجات بصور/أيقونات + إجمالي جارٍ + إضافة لفاتورة جلسة شغالة.
/// تبويب ثانٍ (للمالك) لإدارة المنتجات: إضافة/تعديل/إيقاف/حذف.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  ProductCategory? _category;
  int? _sessionId;
  String? _sessionPartitionName;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).valueOrNull?.user;
    final isOwner = user?.role == UserRole.owner;
    final products = ref.watch(productsProvider);
    final live = ref.watch(liveSessionsProvider);

    return AppBackground(
      child: DefaultTabController(
        length: isOwner ? 2 : 1,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
              child: Row(
                children: <Widget>[
                  const Expanded(
                    child: SectionHeader(
                      title: 'المنتجات والمخزون',
                      icon: Icons.inventory_2_outlined,
                    ),
                  ),
                  if (isOwner)
                    IconButton(
                      tooltip: 'إضافة منتج',
                      onPressed: () => _openEditor(null),
                      icon: const Icon(Icons.add_circle_outline),
                      color: AppColors.primaryLight,
                    ),
                ],
              ),
            ),
            if (isOwner)
              const TabBar(
                tabs: <Widget>[
                  Tab(text: 'نقطة البيع'),
                  Tab(text: 'إدارة المنتجات'),
                ],
              ),
            Expanded(
              child: isOwner
                  ? TabBarView(
                      children: <Widget>[
                        _posView(products, live),
                        const ProductsTab(),
                      ],
                    )
                  : _posView(products, live),
            ),
            _runningTotalBar(live),
          ],
        ),
      ),
    );
  }

  Widget _posView(
    AsyncValue<List<Product>> products,
    AsyncValue<List<LivePartitionState>> live,
  ) {
    return products.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => EmptyState(
        icon: Icons.error_outline,
        title: 'تعذّر تحميل المنتجات',
        message: error.toString(),
      ),
      data: (all) {
        final available = all
            .where((product) => product.isActive && !product.isRemoved)
            .toList();
        final filtered = _category == null
            ? available
            : available
                .where((product) => product.category == _category)
                .toList();
        final sessionItems = _sessionId == null
            ? const <OrderItem>[]
            : ref.watch(orderItemsProvider(_sessionId!)).valueOrNull ??
                const <OrderItem>[];
        final counts = <int, int>{};
        for (final item in sessionItems) {
          final productId = item.productId;
          if (productId == null) {
            continue;
          }
          counts.update(productId, (count) => count + item.quantity,
              ifAbsent: () => item.quantity);
        }
        return Column(
          children: <Widget>[
            _sessionPicker(live),
            _categoryChips(),
            if (filtered.isEmpty)
              const Expanded(
                child: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'لا توجد منتجات هنا',
                  message: 'أضف منتجات من تبويب الإدارة أو غيّر التصنيف.',
                ),
              )
            else
              Expanded(
                child: StaggeredGrid(
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
                  crossAxisCount: 3,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) =>
                      _ProductCard(
                        product: filtered[index],
                        addedCount: counts[filtered[index].id] ?? 0,
                        onAdd: () => _addToSession(filtered[index]),
                      ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _sessionPicker(AsyncValue<List<LivePartitionState>> live) {
    return live.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (items) {
        final active = items.where((item) => item.hasSession).toList();
        if (active.isEmpty) {
          return Container(
            margin: const EdgeInsets.fromLTRB(22, 10, 22, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warning.withOpacity(0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: <Widget>[
                Icon(Icons.info_outline, size: 18, color: AppColors.warning),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'لا توجد جلسات شغالة — ابدأ جلسة من شاشة الأجهزة أولًا لتبيع لها.',
                    style: TextStyle(
                      color: AppColors.warning,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
          child: Row(
            children: <Widget>[
              const Icon(
                Icons.play_circle_outline,
                size: 18,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              const Text(
                'الجلسة:',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              for (final item in active)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(item.partition.name),
                    selected: _sessionId == item.session!.id,
                    onSelected: (_) => setState(() {
                      _sessionId = item.session!.id;
                      _sessionPartitionName = item.partition.name;
                    }),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _categoryChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 4),
      child: Row(
        children: <Widget>[
          _categoryChip(null, 'الكل'),
          for (final category in ProductCategory.values)
            _categoryChip(category, category.label),
        ],
      ),
    );
  }

  Widget _categoryChip(ProductCategory? category, String label) {
    final selected = _category == category;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _category = category),
      ),
    );
  }

  Future<void> _addToSession(Product product) async {
    if (_sessionId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('اختر جلسة شغالة من الأعلى أولًا'),
        ),
      );
      return;
    }
    final actorId = ref.read(authControllerProvider).valueOrNull?.user?.id;
    if (actorId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا يوجد مستخدم نشط')),
      );
      return;
    }
    final sessionId = _sessionId!;
    final orderRepository = ref.read(orderRepositoryProvider);
    final before = (await orderRepository.listActiveForSession(sessionId))
        .where((item) => item.productId == product.id)
        .firstOrNull;
    final database = ref.read(appDatabaseProvider).database;
    await database.transaction((txn) async {
      final itemId = await orderRepository.addItem(
        sessionId: sessionId,
        product: product,
        quantity: 1,
        addedByUserId: actorId,
        executor: txn,
      );
      final afterQuantity = (before?.quantity ?? 0) + 1;
      await ref.read(auditServiceProvider).record(
            action: 'إضافة عنصر طلب',
            actorUserId: actorId,
            entityType: 'order_item',
            entityId: itemId,
            details:
                'الجلسة: $sessionId — ${product.name} × $afterQuantity (من شاشة المنتجات)',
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
    ref.invalidate(orderItemsProvider(sessionId));
    await ref.read(liveSessionsProvider.notifier).reload();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'أُضيف ${product.name} إلى ${_sessionPartitionName ?? 'الجلسة'}',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  /// شريط الإجمالي الجاري — إجمالي طلبات الجلسة المختارة الحقيقي
  /// (من حالة الجلسة الحية، لا عدّاد محلي).
  Widget _runningTotalBar(AsyncValue<List<LivePartitionState>> live) {
    final liveList = live.valueOrNull ?? const <LivePartitionState>[];
    final selected = _sessionId == null
        ? null
        : liveList
            .where((entry) => entry.session?.id == _sessionId)
            .firstOrNull;
    final extrasTotal = selected?.extrasAmount ?? 0;
    final sessionTotal = selected?.totalAmount ?? 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.outline)),
      ),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.shopping_cart_outlined,
              size: 19,
              color: AppColors.primaryLight,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  selected == null
                      ? 'إجمالي طلبات الجلسة'
                      : 'طلبات ${_sessionPartitionName ?? 'الجلسة'} — الإجمالي الكلي ${Money.format(sessionTotal)}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  Money.format(extrasTotal),
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (_sessionId != null)
            ElevatedButton.icon(
              onPressed: () {
                final sessionId = _sessionId;
                if (sessionId == null) {
                  return;
                }
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CheckoutScreen(sessionId: sessionId),
                  ),
                );
              },
              icon: const Icon(Icons.receipt_long_outlined, size: 18),
              label: const Text('إنهاء والدفع'),
            ),
        ],
      ),
    );
  }

  Future<void> _openEditor(Product? product) async {
    await showBlurredDialog<void>(
      context: context,
      builder: (_) => ProductEditorDialog(existing: product),
    );
  }
}

IconData _categoryIcon(ProductCategory category) {
  switch (category) {
    case ProductCategory.hotDrinks:
      return Icons.coffee_outlined;
    case ProductCategory.coldDrinks:
      return Icons.local_drink_outlined;
    case ProductCategory.foods:
      return Icons.fastfood_outlined;
    case ProductCategory.snacks:
      return Icons.cookie_outlined;
  }
}

Color _categoryColor(ProductCategory category) {
  switch (category) {
    case ProductCategory.hotDrinks:
      return AppColors.warning;
    case ProductCategory.coldDrinks:
      return AppColors.accent;
    case ProductCategory.foods:
      return AppColors.success;
    case ProductCategory.snacks:
      return AppColors.vip;
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.addedCount,
    required this.onAdd,
  });

  final Product product;
  final int addedCount;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final color = _categoryColor(product.category);
    return GlassCard(
      onTap: onAdd,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  _categoryIcon(product.category),
                  size: 20,
                  color: color,
                ),
              ),
              const Spacer(),
              if (addedCount > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '×$addedCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            product.category.label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const Spacer(),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  Money.format(product.salePrice),
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: AppColors.primaryGradient,
                  ),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.add, size: 18, color: Colors.white),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
