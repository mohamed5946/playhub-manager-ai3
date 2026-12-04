import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/app_settings.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/customer_repository.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/services/loyalty_service.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/partitions/session_actions_controller.dart';
import 'package:playhub_manager/src/providers.dart';

import 'helpers/test_fixtures.dart';

void main() {
  const loyalty = LoyaltyService();

  group('حساب خصم الولاء', () {
    test('النطاق "لعب": الخصم على الأساسي + الوقت الإضافي', () {
      expect(
        loyalty.discountFor(
          basePlayAmount: 4000,
          overtimeAmount: 1500,
          extrasAmount: 500,
          percent: 10,
          scope: LoyaltyDiscountScope.play,
          hasCustomer: true,
        ),
        550,
      );
    });

    test('النطاق "إجمالي": الخصم على الأساسي + الوقت الإضافي + الطلبات', () {
      expect(
        loyalty.discountFor(
          basePlayAmount: 4000,
          overtimeAmount: 1500,
          extrasAmount: 500,
          percent: 10,
          scope: LoyaltyDiscountScope.total,
          hasCustomer: true,
        ),
        600,
      );
    });

    test('مثال القرار: أساسي 30 + إضافي 15 = 45، وخصم 10% = 4.50', () {
      // 3000 + 1500 = 4500 قرشًا؛ 10% = 450 قرشًا؛ اللعب بعد الخصم 4050.
      final discount = loyalty.discountFor(
        basePlayAmount: 3000,
        overtimeAmount: 1500,
        extrasAmount: 0,
        percent: 10,
        scope: LoyaltyDiscountScope.play,
        hasCustomer: true,
      );
      expect(discount, 450);
      expect(3000 + 1500 - discount, 4050);
    });

    test('الخصم يُقرَّب لفوق', () {
      // 3333 × 10% = 333.3 قرشًا ← 334 قرشًا.
      expect(
        loyalty.discountFor(
          basePlayAmount: 3333,
          overtimeAmount: 0,
          extrasAmount: 0,
          percent: 10,
          scope: LoyaltyDiscountScope.play,
          hasCustomer: true,
        ),
        334,
      );
    });

    test('نسبة 0 تعني بلا خصم', () {
      expect(
        loyalty.discountFor(
          basePlayAmount: 4000,
          overtimeAmount: 0,
          extrasAmount: 500,
          percent: 0,
          scope: LoyaltyDiscountScope.total,
          hasCustomer: true,
        ),
        0,
      );
    });

    test('بلا عميل مسجّل لا يوجد خصم ولو النسبة أكبر من صفر', () {
      expect(
        loyalty.discountFor(
          basePlayAmount: 4000,
          overtimeAmount: 0,
          extrasAmount: 0,
          percent: 10,
          scope: LoyaltyDiscountScope.play,
          hasCustomer: false,
        ),
        0,
      );
    });

    test('النسبة فوق 100 تُقيَّد عند 100 ولا يتجاوز الخصم الأساس', () {
      expect(
        loyalty.discountFor(
          basePlayAmount: 4000,
          overtimeAmount: 0,
          extrasAmount: 0,
          percent: 150,
          scope: LoyaltyDiscountScope.play,
          hasCustomer: true,
        ),
        4000,
      );
    });
  });

  group('عملاء الولاء', () {
    late TestFixtures fixture;
    late CustomerRepository customers;

    setUp(() async {
      fixture = await TestFixtures.create();
      customers = CustomerRepository(fixture.database);
    });

    tearDown(() async {
      await fixture.close();
    });

    test('أول زيارة تنشئ العميل بزيارة واحدة', () async {
      final created = await customers.recordVisit(
        mobile: '01001234567',
        name: 'أحمد',
      );

      expect(created.visits, 1);
      expect(created.name, 'أحمد');
      expect(created.totalDiscountPiasters, 0);
    });

    test('الزيارة الثانية لنفس الجوال تزيد العدّاد ولا تنشئ صفًا جديدًا', () async {
      await customers.recordVisit(mobile: '01001234567', name: 'أحمد');
      final second = await customers.recordVisit(mobile: '01001234567');

      expect(second.visits, 2);
      expect(second.name, 'أحمد');

      final all = await customers.listAll();
      expect(all.length, 1);
    });

    test('الاسم المكتوب يحدّث اسم العميل العائد، والفارغ لا يمسحه', () async {
      await customers.recordVisit(mobile: '01001234567', name: 'أحمد');
      final renamed =
          await customers.recordVisit(mobile: '01001234567', name: 'محمد');
      expect(renamed.name, 'محمد');
      expect(renamed.visits, 2);

      final kept = await customers.recordVisit(mobile: '01001234567');
      expect(kept.name, 'محمد');
      expect(kept.visits, 3);
    });

    test('المطابقة بالجوال تتجاهل المسافات والأرقام المشرقية', () async {
      await customers.recordVisit(mobile: '0100 123 4567', name: 'أحمد');

      final found = await customers.findByMobile('٠١٠٠١٢٣٤٥٦٧');
      expect(found, isNotNull);
      expect(found!.name, 'أحمد');
      expect(found.mobile, '01001234567');
    });

    test('جوال غير مسجّل لا يطابق أحدًا', () async {
      expect(await customers.findByMobile('01111111111'), isNull);
      expect(await customers.findByMobile(''), isNull);
    });

    test('خصومات الفواتير تتراكم في إجمالي خصومات العميل', () async {
      await customers.recordVisit(mobile: '01001234567', name: 'أحمد');
      await customers.addDiscount(mobile: '01001234567', amountPiasters: 400);
      await customers.addDiscount(mobile: '01001234567', amountPiasters: 250);

      final found = await customers.findByMobile('01001234567');
      expect(found!.totalDiscountPiasters, 650);
    });

    test('القائمة مرتبة بالأكثر زيارة أولًا', () async {
      await customers.recordVisit(mobile: '01000000001', name: 'الأول');
      await customers.recordVisit(mobile: '01000000002', name: 'الثاني');
      await customers.recordVisit(mobile: '01000000002');

      final all = await customers.listAll();
      expect(all.first.mobile, '01000000002');
      expect(all.first.visits, 2);
      expect(all.last.mobile, '01000000001');
    });
  });

  group('إعدادات الولاء', () {
    late TestFixtures fixture;
    late SettingsRepository settings;

    setUp(() async {
      fixture = await TestFixtures.create();
      settings = SettingsRepository(fixture.database);
    });

    tearDown(() async {
      await fixture.close();
    });

    test('الافتراضي: نسبة 0 ونطاق اللعب', () async {
      final loaded = await settings.loadAppSettings();
      expect(loaded.loyaltyDiscountPercent, 0);
      expect(loaded.loyaltyDiscountScope, LoyaltyDiscountScope.play);
    });

    test('حفظ النسبة والنطاق ثم قراءتهما', () async {
      final current = await settings.loadAppSettings();
      await settings.saveAppSettings(current.copyWith(
        loyaltyDiscountPercent: 10,
        loyaltyDiscountScope: LoyaltyDiscountScope.total,
      ));

      final loaded = await settings.loadAppSettings();
      expect(loaded.loyaltyDiscountPercent, 10);
      expect(loaded.loyaltyDiscountScope, LoyaltyDiscountScope.total);
    });
  });

  group('بدء جلسة بعميل وإنهاؤها', () {
    late TestFixtures fixture;
    late ProviderContainer container;
    late SessionRepository sessions;
    late CustomerRepository customers;

    setUp(() async {
      fixture = await TestFixtures.create();
      container = ProviderContainer(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(fixture.database),
        ],
      );
      sessions = SessionRepository(
        appDatabase: fixture.database,
        pricing: const PricingService(),
      );
      customers = CustomerRepository(fixture.database);
    });

    tearDown(() async {
      container.dispose();
      await fixture.close();
    });

    test('بدء جلسة بجوال يسجّل الزيارة ويحفظ الجوال على الجلسة', () async {
      final partitions = await fixture.partitions();
      final controller = container.read(sessionActionsProvider.notifier);

      final result = await controller.start(
        partitionId: partitions.first.id,
        sessionType: SessionType.payAsYouPlay,
        customerName: 'أحمد',
        customerMobile: '01001234567',
      );

      expect(result.success, isTrue);
      final session = await sessions.findById(result.sessionId!);
      expect(session!.customerMobile, '01001234567');
      expect(session.customerName, 'أحمد');

      final customer = await customers.findByMobile('01001234567');
      expect(customer, isNotNull);
      expect(customer!.visits, 1);
    });

    test('جلسة بلا اسم ولا جوال تبدأ عاديًا', () async {
      final partitions = await fixture.partitions();
      final controller = container.read(sessionActionsProvider.notifier);

      final result = await controller.start(
        partitionId: partitions.first.id,
        sessionType: SessionType.payAsYouPlay,
      );

      expect(result.success, isTrue);
      final session = await sessions.findById(result.sessionId!);
      expect(session!.customerMobile, isNull);
      expect(session.customerName, isNull);
    });

    test('إنهاء جلسة ثابتة متجاوزة يحفظ الوقت الإضافي محصَّلًا', () async {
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
      final asOf = session!.startedAt.add(const Duration(minutes: 90));

      final invoice = await sessions.endSessionAndInvoice(
        sessionId: sessionId,
        discountAmount: 0,
        paymentMethod: PaymentMethod.cash,
        cashAmount: 7000,
        electronicAmount: 0,
        invoicePrefix: 'PH',
        asOf: asOf,
      );

      // 30 دقيقة زيادة = بلوكان × 1500 قرش.
      expect(invoice.playAmount, 7000);
      expect(invoice.basePlayAmount, 4000);
      expect(invoice.overtimeMinutes, 30);
      expect(invoice.overtimeAmountPiasters, 3000);
      expect(invoice.overtimeCharged, isTrue);
      expect(invoice.totalAmount, 7000);
    });

    test('إعفاء الوقت الإضافي يحفظ الفاتورة بالأساسي فقط ويسجّل الإعفاء', () async {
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
      final asOf = session!.startedAt.add(const Duration(minutes: 90));
      final charge = sessions.liveCharge(session, now: asOf);

      final invoice = await sessions.endSessionAndInvoice(
        sessionId: sessionId,
        discountAmount: 0,
        paymentMethod: PaymentMethod.cash,
        cashAmount: 4000,
        electronicAmount: 0,
        invoicePrefix: 'PH',
        asOf: asOf,
        frozenBasePlayAmount: charge.basePlayAmount,
        frozenOvertimeMinutes: charge.overtimeMinutes,
        frozenOvertimeAmount: charge.overtimeAmountPiasters,
        overtimeCharged: false,
      );

      expect(invoice.playAmount, 4000);
      expect(invoice.basePlayAmount, 4000);
      expect(invoice.overtimeMinutes, 30);
      expect(invoice.overtimeAmountPiasters, 3000);
      expect(invoice.overtimeCharged, isFalse);
      expect(invoice.totalAmount, 4000);
    });

    test('خصم الولاء يُحفظ على الفاتورة ويتراكم للعميل', () async {
      await customers.recordVisit(mobile: '01001234567', name: 'أحمد');
      final partitions = await fixture.partitions();
      final sessionId = await sessions.startSession(
        partitionId: partitions.first.id,
        employeeId: null,
        sessionType: SessionType.fixed,
        effectiveRate: 6000,
        config: testPricing(),
        fixedMinutes: 60,
        fixedAmount: 4000,
        customerName: 'أحمد',
        customerMobile: '01001234567',
      );

      final invoice = await sessions.endSessionAndInvoice(
        sessionId: sessionId,
        discountAmount: 0,
        paymentMethod: PaymentMethod.cash,
        cashAmount: 3600,
        electronicAmount: 0,
        invoicePrefix: 'PH',
        loyaltyDiscountAmount: 400,
      );

      expect(invoice.playAmount, 4000);
      expect(invoice.loyaltyDiscountPiasters, 400);
      expect(invoice.customerMobile, '01001234567');
      expect(invoice.totalAmount, 3600);

      final customer = await customers.findByMobile('01001234567');
      expect(customer!.totalDiscountPiasters, 400);
    });

    test('القاعدة المعتمدة: خصم الولاء يشمل الوقت الإضافي', () async {
      await customers.recordVisit(mobile: '01001234567', name: 'أحمد');
      final partitions = await fixture.partitions();
      final sessionId = await sessions.startSession(
        partitionId: partitions.first.id,
        employeeId: null,
        sessionType: SessionType.fixed,
        effectiveRate: 6000,
        config: testPricing(),
        fixedMinutes: 60,
        fixedAmount: 4000,
        customerName: 'أحمد',
        customerMobile: '01001234567',
      );
      final session = await sessions.findById(sessionId);
      final asOf = session!.startedAt.add(const Duration(minutes: 120));
      final charge = sessions.liveCharge(session, now: asOf);
      // 60 دقيقة زيادة = 4 بلوكات × 1500 = 6000 قرشًا.
      expect(charge.overtimeAmountPiasters, 6000);
      // خصم ولاء 10% على (الأساسي 4000 + الزيادة 6000) = 1000.
      final discount = loyalty.discountFor(
        basePlayAmount: charge.basePlayAmount,
        overtimeAmount: charge.overtimeAmountPiasters,
        extrasAmount: 0,
        percent: 10,
        scope: LoyaltyDiscountScope.play,
        hasCustomer: true,
      );
      expect(discount, 1000);

      final charged = await sessions.endSessionAndInvoice(
        sessionId: sessionId,
        discountAmount: 0,
        paymentMethod: PaymentMethod.cash,
        cashAmount: 9000,
        electronicAmount: 0,
        invoicePrefix: 'PH',
        asOf: asOf,
        frozenBasePlayAmount: charge.basePlayAmount,
        frozenOvertimeMinutes: charge.overtimeMinutes,
        frozenOvertimeAmount: charge.overtimeAmountPiasters,
        overtimeCharged: true,
        loyaltyDiscountAmount: discount,
      );
      // 4000 أساسي + 6000 زيادة − 1000 خصم = 9000.
      expect(charged.totalAmount, 9000);
      expect(charged.playAmount, 10000);
      expect(charged.loyaltyDiscountPiasters, 1000);
    });
  });
}
