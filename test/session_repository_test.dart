import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/partition_status.dart';
import 'package:playhub_manager/src/data/models/session_status.dart';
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

  test('بدء جلسة يغيّر حالة الجهاز إلى "يعمل"', () async {
    final partitions = await fixture.partitions();

    await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );

    final active = await sessions.activeForPartition(partitions.first.id);
    expect(active, isNotNull);
    expect(active!.status, SessionStatus.running);
  });

  test('لا يُسمح بجلسة نشطة ثانية على الجهاز نفسه', () async {
    final partitions = await fixture.partitions();

    await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );

    expect(
      () => sessions.startSession(
        partitionId: partitions.first.id,
        employeeId: null,
        sessionType: SessionType.payAsYouPlay,
        effectiveRate: 6000,
        config: testPricing(),
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('الإيقاف المؤقت يجمّد العدّاد والاستكمال يعيده', () async {
    final partitions = await fixture.partitions();
    final sessionId = await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );

    await sessions.pause(sessionId);
    final paused = await sessions.findById(sessionId);
    expect(paused!.status, SessionStatus.paused);
    expect(paused.pausedAt, isNotNull);

    await sessions.resume(sessionId);
    final resumed = await sessions.findById(sessionId);
    expect(resumed!.status, SessionStatus.running);
    expect(resumed.pausedAt, isNull);
  });

  test('إنهاء الجلسة يصدر الفاتورة ويحرّر الجهاز في عملية واحدة', () async {
    final partitions = await fixture.partitions();
    final product = await fixture.product();

    final sessionId = await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );
    await orders.addItem(sessionId: sessionId, product: product, quantity: 3, addedByUserId: 1);

    final invoice = await sessions.endSessionAndInvoice(
      sessionId: sessionId,
      discountAmount: 0,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 0,
      electronicAmount: 0,
      invoicePrefix: 'INV',
    );

    expect(invoice.invoiceNumber, 'INV-00001');
    expect(invoice.extrasAmount, 1500);
    expect(invoice.totalAmount, invoice.playAmount + 1500);

    final session = await sessions.findById(sessionId);
    expect(session!.status, SessionStatus.ended);
    expect(session.invoiceId, invoice.id);

    final active = await sessions.activeForPartition(partitions.first.id);
    expect(active, isNull);
  });

  test('إنهاء الجلسة يحرّر وحدة الـ Partition نفسها لا وحدة رقم الجلسة',
      () async {
    // ثلاث وحدات وأربع جلسات: أرقام الجلسات لا تطابق أرقام الوحدات.
    final wide = await TestFixtures.create(partitions: 3);
    final wideSessions = SessionRepository(
      appDatabase: wide.database,
      pricing: const PricingService(),
    );
    final units = await wide.partitions();

    final first = await wideSessions.startSession(
      partitionId: units[2].id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );
    final second = await wideSessions.startSession(
      partitionId: units[0].id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );
    final third = await wideSessions.startSession(
      partitionId: units[1].id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );

    // معرّف الجلسة الثاني مختلف تمامًا عن معرّف وحدته.
    expect(second, isNot(units[0].id));
    expect(first, isNot(third));

    await wideSessions.endSessionAndInvoice(
      sessionId: second,
      discountAmount: 0,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 0,
      electronicAmount: 0,
      invoicePrefix: 'INV',
    );

    // الوحدة صاحبة الجلسة تحرّرت.
    final released = await wide.partition(units[0].id);
    expect(released.status, PartitionStatus.available);

    // والوحدات التي عليها جلسات أخرى ما زالت شغالة.
    expect((await wide.partition(units[1].id)).status, PartitionStatus.running);
    expect((await wide.partition(units[2].id)).status, PartitionStatus.running);

    await wide.close();
  });

  test('الخصم لا يتجاوز قيمة الفاتورة', () async {
    final partitions = await fixture.partitions();
    final sessionId = await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );

    final invoice = await sessions.endSessionAndInvoice(
      sessionId: sessionId,
      discountAmount: 999900,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 0,
      electronicAmount: 0,
      invoicePrefix: 'INV',
    );

    expect(invoice.discountAmount, invoice.playAmount);
    expect(invoice.totalAmount, 0);
  });

  test('الطلبات تدخل فاتورة نهاية الجلسة', () async {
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
    await orders.addItem(sessionId: sessionId, product: product, quantity: 1, addedByUserId: 1);

    final items = await orders.listForSession(sessionId);
    // إضافة نفس المنتج مرتين تدمج في سطر واحد (كمية 3).
    expect(items.length, 1);
    expect(items.first.quantity, 3);
    expect(items.first.lineTotal, 1500);
    expect(await orders.extrasTotal(sessionId), 1500);
  });

  test('الاسترجاع بعد إعادة التشغيل يحسب المبلغ من الأوقات الفعلية', () async {
    final partitions = await fixture.partitions();
    final sessionId = await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );
    // مهلة 10ms حتى تستقر الجلسة في دقيقة واحدة — وإلا قد تحسب أول
    // مزامنة 0 قرش والثانية 100 قرش فيفشل اختبار الثبات.
    await Future.delayed(const Duration(milliseconds: 10));

    // محاكاة إعادة التشغيل: إعادة حساب المبالغ من الطوابع الزمنية المحفوظة.
    await sessions.syncLiveAmounts();
    final first = await sessions.findById(sessionId);
    await sessions.syncLiveAmounts();
    final second = await sessions.findById(sessionId);

    expect(second!.rateSnapshot, first!.rateSnapshot);
    expect(second.playAmount, first.playAmount);
    expect(second.status, SessionStatus.running);
    expect(second.playAmount, greaterThanOrEqualTo(first.playAmount));
  });

  test('الجلسة الثابتة بعد مدتها تُحسَب ببلوكات الوقت الإضافي', () async {
    final partitions = await fixture.partitions();
    final sessionId = await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.fixed,
      effectiveRate: 6000,
      config: testPricing(),
      fixedMinutes: 60,
      fixedAmount: 4000,
    );

    final session = await sessions.findById(sessionId);
    final charge = sessions.liveCharge(
      session!,
      now: session.startedAt.add(const Duration(minutes: 90)),
    );

    // 30 دقيقة زيادة = بلوكان × 1500 قرش.
    expect(charge.playAmount, 7000);
    expect(charge.basePlayAmount, 4000);
    expect(charge.billedMinutes, 90);
    expect(charge.isOvertime, isTrue);
    expect(charge.overtimeMinutes, 30);
    expect(charge.overtimeAmountPiasters, 3000);
  });
}
