import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/audit_repository.dart';
import 'package:playhub_manager/src/data/repositories/order_repository.dart';
import 'package:playhub_manager/src/data/repositories/product_repository.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';

import 'helpers/test_fixtures.dart';

void main() {
  late TestFixtures fixture;
  late ProductRepository products;
  late OrderRepository orders;
  late SessionRepository sessions;
  late AuditRepository audit;

  setUp(() async {
    fixture = await TestFixtures.create();
    products = ProductRepository(fixture.database);
    orders = OrderRepository(fixture.database);
    sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );
    audit = AuditRepository(fixture.database);
  });

  tearDown(() async {
    await fixture.close();
  });

  group('الحذف الناعم للمنتجات', () {
    test('الصنف المحذوف يختفي من البيع ويبقى في السجل مع السبب', () async {
      final product = await fixture.product();

      await products.softDelete(
        product.id,
        reason: 'العبوة تالفة',
        removedBy: 'المالك',
      );

      expect((await products.listActive()).isEmpty, isTrue);

      final all = await products.listAll();
      expect(all.length, 1);
      expect(all.first.isRemoved, isTrue);
      expect(all.first.removedReason, 'العبوة تالفة');
      expect(all.first.removedBy, 'المالك');
      expect(all.first.removedAt, isNotNull);

      final removed = await products.listRemoved();
      expect(removed.length, 1);
      expect(removed.first.name, 'شاي');
    });

    test('إعادة الصنف للخدمة تلغي سبب الحذف', () async {
      final product = await fixture.product();
      await products.softDelete(
        product.id,
        reason: 'تالف',
        removedBy: 'المالك',
      );

      await products.restore(product.id);

      final restored = await products.findById(product.id);
      expect(restored!.isRemoved, isFalse);
      expect(restored.removedReason, isNull);
      expect((await products.listActive()).length, 1);
    });
  });

  group('الحذف الناعم لسطور الطلبات', () {
    test('السطر المحذوف لا يدخل الإجمالي ولا الفاتورة ويبقى في السجل',
        () async {
      final partitions = await fixture.partitions();
      final product = await fixture.product();
      final sessionId = await sessions.startSession(
        partitionId: partitions.first.id,
        employeeId: null,
        sessionType: SessionType.payAsYouPlay,
        effectiveRate: 6000,
        config: testPricing(),
      );
      await orders.addItem(sessionId: sessionId, product: product, quantity: 2, addedByUserId: 1);

      final items = await orders.listForSession(sessionId);
      expect(items.length, 1);

      await orders.softRemove(items.first.id, reason: 'العميل غيّر رأيه', removedByUserId: 1);

      // السجل يحتفظ بالسطر وعلامة الحذف.
      final after = await orders.listForSession(sessionId);
      expect(after.length, 1);
      expect(after.first.isRemoved, isTrue);
      expect(after.first.removedReason, 'العميل غيّر رأيه');

      // الإجمالي الحيّ لا يحتسبه.
      expect(await orders.extrasTotal(sessionId), 0);

      // الفاتورة لا تحتسبه.
      final invoice = await sessions.endSessionAndInvoice(
        sessionId: sessionId,
        discountAmount: 0,
        paymentMethod: PaymentMethod.cash,
        cashAmount: 0,
        electronicAmount: 0,
        invoicePrefix: 'INV',
      );
      expect(invoice.extrasAmount, 0);
      expect(invoice.totalAmount, invoice.playAmount);
    });

    test('السطر غير المحذوف يدخل الإجمالي', () async {
      final partitions = await fixture.partitions();
      final product = await fixture.product();
      final sessionId = await sessions.startSession(
        partitionId: partitions.first.id,
        employeeId: null,
        sessionType: SessionType.payAsYouPlay,
        effectiveRate: 6000,
        config: testPricing(),
      );
      await orders.addItem(sessionId: sessionId, product: product, quantity: 2, addedByUserId: 1);

      expect(await orders.extrasTotal(sessionId), 1000);

      final totals = await orders.totalsForSessions(<int>[sessionId]);
      expect(totals[sessionId], 1000);
    });
  });

  test('عملية الحذف تُسجَّل في سجل التدقيق', () async {
    final product = await fixture.product();

    await audit.log(
      action: 'حذف منتج',
      actor: 'المالك',
      entityType: 'product',
      entityId: product.id,
      details: 'شاي — السبب: تالف — بموافقة الأدمن',
    );

    final entries = await audit.recent();
    expect(entries.length, 1);
    expect(entries.first.action, 'حذف منتج');
    expect(entries.first.details, contains('السبب: تالف'));
  });
}
