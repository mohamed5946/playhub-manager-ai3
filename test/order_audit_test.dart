import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/order_repository.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/repositories/product_repository.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';

import 'helpers/test_fixtures.dart';

void main() {
  late TestFixtures fixture;
  late SessionRepository sessions;
  late OrderRepository orders;

  setUp(() async {
    fixture = await TestFixtures.create();
    sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );
    orders = OrderRepository(fixture.database);
  });

  tearDown(() async {
    await fixture.close();
  });

  Future<int> startSession() async {
    final partitions = await fixture.partitions();
    return sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: 1,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );
  }

  test('ثلاث نقرات على نفس المنتج سطر واحد ×3', () async {
    final sessionId = await startSession();
    final product = await fixture.product();
    for (var i = 0; i < 3; i++) {
      await orders.addItem(
        sessionId: sessionId,
        product: product,
        addedByUserId: 1,
      );
    }
    final items = await orders.listActiveForSession(sessionId);
    expect(items.length, 1);
    expect(items.first.quantity, 3);
    expect(items.first.lineTotal, product.salePrice * 3);
  });

  test('الإضافة تسجّل من أضاف السطر', () async {
    final sessionId = await startSession();
    final product = await fixture.product();
    // معرّف مستخدم حقيقي: FK إلى users يرفض رقمًا غير موجود.
    final secondId = await UserRepository(fixture.database).createUser(
      username: 'tester2',
      displayName: 'موظف ثانٍ',
      role: UserRole.cashier,
      passwordHash: 'test-only-hash',
    );
    await orders.addItem(
      sessionId: sessionId,
      product: product,
      addedByUserId: secondId,
    );
    final items = await orders.listActiveForSession(sessionId);
    expect(items.first.addedByUserId, secondId);
  });

  test('لا بيع في جلسة منتهية أو لمنتج غير نشط', () async {
    final sessionId = await startSession();
    final product = await fixture.product();
    // إنهاء الجلسة عبر إنهاء ودفع فوري (بلا فاتورة تفصيلية هنا:
    // نوقف الجلسة بإنهائها من المستودع مباشرة).
    await sessions.endSessionAndInvoice(
      sessionId: sessionId,
      discountAmount: 0,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 0,
      electronicAmount: 0,
      invoicePrefix: 'PH',
      frozenPlayAmount: 0,
      frozenExtrasTotal: 0,
    );
    expect(
      () => orders.addItem(
        sessionId: sessionId,
        product: product,
        addedByUserId: 1,
      ),
      throwsStateError,
    );

    // منتج غير نشط على جلسة جديدة.
    final sessionId2 = await startSession();
    await ProductRepository(fixture.database)
        .setActive(product.id, false);
    final inactive =
        (await ProductRepository(fixture.database).findById(product.id))!;
    expect(inactive.isActive, isFalse);
    expect(
      () => orders.addItem(
        sessionId: sessionId2,
        product: inactive,
        addedByUserId: 1,
      ),
      throwsStateError,
    );
  });

  test('الحذف الناعم يستبعد السطر من الإجمالي ويبقيه في السجل', () async {
    final sessionId = await startSession();
    final product = await fixture.product();
    final itemId = await orders.addItem(
      sessionId: sessionId,
      product: product,
      addedByUserId: 1,
    );
    await orders.softRemove(
      itemId,
      reason: 'أُضيف بالخطأ',
      removedByUserId: fixture.testerId,
    );

    expect(await orders.listActiveForSession(sessionId), isEmpty);
    final all = await orders.listForSession(sessionId);
    expect(all.length, 1);
    expect(all.first.isRemoved, isTrue);
    expect(all.first.removedByUserId, fixture.testerId);
    expect(all.first.removedReason, 'أُضيف بالخطأ');
  });

  test('تعديل الكمية يحدّث إجمالي السطر', () async {
    final sessionId = await startSession();
    final product = await fixture.product();
    final itemId = await orders.addItem(
      sessionId: sessionId,
      product: product,
      addedByUserId: 1,
    );
    await orders.updateQuantity(itemId, 4);
    final items = await orders.listActiveForSession(sessionId);
    expect(items.first.quantity, 4);
    expect(items.first.lineTotal, product.salePrice * 4);
  });
}
