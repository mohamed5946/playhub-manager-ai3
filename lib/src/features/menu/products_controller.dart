import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/seed_data.dart';
import '../../data/models/product.dart';
import '../../data/models/product_category.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';

/// كتالوج المنتجات النشط — يقرأه الموظف للبيع ويعدّله الأدمن فقط.
class ProductsController extends AsyncNotifier<List<Product>> {
  @override
  Future<List<Product>> build() async {
    return ref.watch(productRepositoryProvider).listAll();
  }

  /// الأصناف المتاحة للبيع فقط: نشطة وغير محذوفة.
  List<Product> get available =>
      state.valueOrNull
          ?.where((product) => product.isActive && !product.isRemoved)
          .toList() ??
      const <Product>[];

  Future<void> reload() async {
    state = AsyncValue<List<Product>>.data(
      await ref.read(productRepositoryProvider).listAll(),
    );
  }

  /// إضافة أو تعديل منتج.
  Future<void> save({
    Product? existing,
    required String name,
    required ProductCategory category,
    required int salePrice,
    int? purchasePrice,
  }) async {
    final repository = ref.read(productRepositoryProvider);
    final audit = ref.read(auditServiceProvider);
    if (existing == null) {
      final id = await repository.create(
        name: name,
        category: category,
        salePrice: salePrice,
        purchasePrice: purchasePrice,
      );
      await audit.record(
        action: 'إضافة منتج',
        actor: _actor,
        entityType: 'product',
        entityId: id,
        details: '$name — ${category.label} — ${salePrice ~/ 100} ج.م',
      );
    } else {
      await repository.update(
        existing.id,
        name: name,
        category: category,
        salePrice: salePrice,
        purchasePrice: purchasePrice,
        clearPurchasePrice: purchasePrice == null,
      );
      await audit.record(
        action: 'تعديل منتج',
        actor: _actor,
        entityType: 'product',
        entityId: existing.id,
        details: '$name — ${category.label} — ${salePrice ~/ 100} ج.م',
      );
    }
    await reload();
  }

  /// إيقاف أو إعادة تفعيل منتج.
  Future<void> setActive(Product product, bool isActive) async {
    await ref.read(productRepositoryProvider).setActive(product.id, isActive);
    await ref.read(auditServiceProvider).record(
          action: isActive ? 'إعادة تفعيل منتج' : 'إيقاف منتج',
          actor: _actor,
          entityType: 'product',
          entityId: product.id,
          details: product.name,
        );
    await reload();
  }

  /// حذف ناعم لمنتج: يختفي من البيع ويبقى في السجل مع السبب والفاعل.
  Future<void> remove(
    Product product, {
    required String reason,
    required bool adminApproved,
  }) async {
    final repository = ref.read(productRepositoryProvider);
    await repository.softDelete(
      product.id,
      reason: reason,
      removedBy: _actor,
    );
    await ref.read(auditServiceProvider).record(
          action: 'حذف منتج',
          actor: _actor,
          entityType: 'product',
          entityId: product.id,
          details: '${product.name} — السبب: $reason'
              '${adminApproved ? ' — بموافقة الأدمن' : ''}',
        );
    await reload();
  }

  /// إعادة صنف محذوف إلى الخدمة.
  Future<void> restore(Product product) async {
    await ref.read(productRepositoryProvider).restore(product.id);
    await ref.read(auditServiceProvider).record(
          action: 'إعادة منتج محذوف',
          actor: _actor,
          entityType: 'product',
          entityId: product.id,
          details: product.name,
        );
    await reload();
  }

  /// تعبئة قائمة البداية بطلب من الأدمن.
  Future<int> loadStarterCatalog() async {
    final repository = ref.read(productRepositoryProvider);
    var count = 0;
    for (final item in starterCatalog) {
      final existing = await repository.listAll();
      if (existing.any((product) => product.name == item.name)) {
        continue;
      }
      await repository.create(
        name: item.name,
        category: item.category,
        salePrice: item.pricePiasters,
      );
      count++;
    }
    await ref.read(auditServiceProvider).record(
          action: 'تعبئة قائمة البداية',
          actor: _actor,
          entityType: 'product',
          details: 'أصناف مضافة: $count',
        );
    await reload();
    return count;
  }

  String get _actor =>
      ref.read(authControllerProvider).valueOrNull?.user?.username ?? '—';
}

final productsProvider =
    AsyncNotifierProvider<ProductsController, List<Product>>(
        ProductsController.new);
