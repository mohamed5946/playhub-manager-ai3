import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/order_repository.dart';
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

  Future<int> startFixed({int minutes = 60, int amount = 6000}) async {
    final partitions = await fixture.partitions();
    return sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.fixed,
      effectiveRate: 6000,
      config: testPricing(),
      fixedMinutes: minutes,
      fixedAmount: amount,
    );
  }

  test('الفاتورة المجمّدة لا تتحرك مع مرور الوقت', () async {
    final partitions = await fixture.partitions();
    final sessionId = await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );
    final session = await sessions.findById(sessionId);
    final startedAt = session!.startedAt;

    // الفاتورة تُجمد على مبلغ اللعب لحظة فتح شاشة الدفع (30 دقيقة)،
    // حتى لو أُنهيت الجلسة بعد 90 دقيقة.
    final frozenAt = startedAt.add(const Duration(minutes: 30));
    final frozenPlay =
        sessions.liveCharge(session, now: frozenAt).playAmount;
    final late = startedAt.add(const Duration(minutes: 90));
    final liveAtLate =
        sessions.liveCharge(session, now: late).playAmount;
    expect(liveAtLate, greaterThan(frozenPlay));

    final product = await fixture.product();
    await orders.addItem(
      sessionId: sessionId,
      product: product,
      addedByUserId: 1,
    );

    final invoice = await sessions.endSessionAndInvoice(
      sessionId: sessionId,
      discountAmount: 0,
      paymentMethod: PaymentMethod.cash,
      cashAmount: frozenPlay + 500,
      electronicAmount: 0,
      invoicePrefix: 'PH',
      asOf: late,
      frozenPlayAmount: frozenPlay,
      frozenExtrasTotal: 500,
    );

    expect(invoice.playAmount, frozenPlay);
    expect(invoice.extrasAmount, 500);
    expect(invoice.totalAmount, frozenPlay + 500);
  });

  test('الخصم أكبر من الفاتورة يُقصّ إلى الإجمالي', () async {
    final sessionId = await startFixed();
    final invoice = await sessions.endSessionAndInvoice(
      sessionId: sessionId,
      discountAmount: 999999,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 0,
      electronicAmount: 0,
      invoicePrefix: 'PH',
      frozenPlayAmount: 6000,
      frozenExtrasTotal: 0,
    );
    expect(invoice.discountAmount, 6000);
    expect(invoice.totalAmount, 0);
  });

  test('إنهاء جلسة منتهية بالفعل يرفض', () async {
    final sessionId = await startFixed();
    await sessions.endSessionAndInvoice(
      sessionId: sessionId,
      discountAmount: 0,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 6000,
      electronicAmount: 0,
      invoicePrefix: 'PH',
      frozenPlayAmount: 6000,
      frozenExtrasTotal: 0,
    );
    expect(
      () => sessions.endSessionAndInvoice(
        sessionId: sessionId,
        discountAmount: 0,
        paymentMethod: PaymentMethod.cash,
        cashAmount: 6000,
        electronicAmount: 0,
        invoicePrefix: 'PH',
        frozenPlayAmount: 6000,
        frozenExtrasTotal: 0,
      ),
      throwsStateError,
    );
  });
}
