import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/app_settings.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/customer_repository.dart';
import 'package:playhub_manager/src/data/repositories/order_repository.dart';
import 'package:playhub_manager/src/data/repositories/partition_repository.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/checkout/checkout_screen.dart';
import 'package:playhub_manager/src/providers.dart';

import '../helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  /// جلسة ثابتة 60 دقيقة بـ 40 جنيهًا، سعر الساعة 60 جنيهًا،
  /// وشاشة الدفع جاهزة.
  Future<({TestFixtures fixture, ProviderContainer container, int sessionId})>
      pumpCheckout(
    WidgetTester tester, {
    int startedMinutesAgo = 0,
    String? customerMobile,
    int loyaltyPercent = 0,
    LoyaltyDiscountScope loyaltyScope = LoyaltyDiscountScope.play,
    bool withOrder = false,
    int fixedAmount = 4000,
  }) async {
    final fixture = await TestFixtures.create(partitions: 1);
    final database = fixture.database;
    final sessions = SessionRepository(
      appDatabase: database,
      pricing: const PricingService(),
    );
    // قاعدة :memory: مشتركة بين اختبارات الملف — وحدة جديدة لكل اختبار
    // حتى لا يرفض بدء الجلسة لوجود جلسة نشطة على الوحدة الأولى.
    final partitionId = await PartitionRepository(database).create(
      name: 'Partition ${DateTime.now().microsecondsSinceEpoch}',
      deviceType: 'PS4',
    );
    final sessionId = await sessions.startSession(
      partitionId: partitionId,
      employeeId: null,
      sessionType: SessionType.fixed,
      effectiveRate: 6000,
      config: testPricing(),
      fixedMinutes: 60,
      fixedAmount: fixedAmount,
      customerMobile: customerMobile,
    );
    if (startedMinutesAgo > 0) {
      final past =
          DateTime.now().subtract(Duration(minutes: startedMinutesAgo));
      await database.database.update(
        'sessions',
        <String, Object?>{'started_at': past.toIso8601String()},
        where: 'id = ?',
        whereArgs: <Object?>[sessionId],
      );
    }
    if (customerMobile != null) {
      await CustomerRepository(database).recordVisit(
        mobile: customerMobile,
        name: 'أحمد',
      );
    }
    if (loyaltyPercent > 0) {
      final settings = SettingsRepository(database);
      final current = await settings.loadAppSettings();
      await settings.saveAppSettings(current.copyWith(
        loyaltyDiscountPercent: loyaltyPercent,
        loyaltyDiscountScope: loyaltyScope,
      ));
    }
    if (withOrder) {
      final product = await fixture.product();
      await OrderRepository(database).addItem(
        sessionId: sessionId,
        product: product,
        addedByUserId: 1,
      );
    }

    // نافذة طويلة حتى تُبنى كل أقسام الشاشة بلا تمرير.
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: CheckoutScreen(sessionId: sessionId),
          ),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return (fixture: fixture, container: container, sessionId: sessionId);
  }

  Future<void> finish(
    WidgetTester tester,
    TestFixtures fixture,
    ProviderContainer container,
  ) async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await fixture.close();
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.textContaining('تأكيد وإنهاء الجلسة'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('الوقت الإضافي يظهر بسطريه واختيار التحصيل يغيّر المطلوب',
      (tester) async {
    final pumped = await pumpCheckout(tester, startedMinutesAgo: 120);
    final fixture = pumped.fixture;
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );

    // 60 دقيقة زيادة = 4 بلوكات × 1500 قرشًا = 6000؛ الإجمالي 100 جنيه.
    expect(find.text('السعر الأساسي'), findsOneWidget);
    expect(find.textContaining('الوقت الإضافي (60 دقيقة)'), findsWidgets);
    expect(find.text('تحصيل الوقت الإضافي (60 دقيقة — 60.00 EGP)'),
        findsOneWidget);
    expect(find.text('إعفاء من الوقت الإضافي'), findsOneWidget);
    expect(
      find.text('تأكيد وإنهاء الجلسة — 100.00 EGP'),
      findsOneWidget,
    );

    // الإعفاء يخفض المطلوب إلى السعر الأساسي وحده (40 جنيهًا).
    await tester.tap(find.text('إعفاء من الوقت الإضافي'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.text('تأكيد وإنهاء الجلسة — 40.00 EGP'),
      findsOneWidget,
    );

    // إعادة التحصيل تعيد المطلوب إلى 100 جنيه.
    await tester.tap(find.textContaining('تحصيل الوقت الإضافي (60 دقيقة'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.text('تأكيد وإنهاء الجلسة — 100.00 EGP'),
      findsOneWidget,
    );

    await confirm(tester);

    final invoice = await sessions.invoiceForSession(pumped.sessionId);
    expect(invoice, isNotNull);
    expect(invoice!.playAmount, 10000);
    expect(invoice.basePlayAmount, 4000);
    expect(invoice.overtimeMinutes, 60);
    expect(invoice.overtimeAmountPiasters, 6000);
    expect(invoice.overtimeCharged, isTrue);
    expect(invoice.totalAmount, 10000);
    expect(find.textContaining('تم التحصيل'), findsOneWidget);

    await finish(tester, fixture, pumped.container);
  });

  testWidgets('الإعفاء يجعل الفاتورة بالأساسي فقط ويسجّل الإعفاء في الإيصال',
      (tester) async {
    final pumped = await pumpCheckout(tester, startedMinutesAgo: 120);
    final fixture = pumped.fixture;
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );

    await tester.tap(find.text('إعفاء من الوقت الإضافي'));
    await tester.pump(const Duration(milliseconds: 200));
    await confirm(tester);

    final invoice = await sessions.invoiceForSession(pumped.sessionId);
    expect(invoice, isNotNull);
    expect(invoice!.playAmount, 4000);
    expect(invoice.basePlayAmount, 4000);
    expect(invoice.overtimeMinutes, 60);
    expect(invoice.overtimeAmountPiasters, 6000);
    expect(invoice.overtimeCharged, isFalse);
    expect(invoice.totalAmount, 4000);
    expect(find.textContaining('معفى'), findsOneWidget);

    await finish(tester, fixture, pumped.container);
  });

  testWidgets('خصم الولاء على اللعب يظهر قبل/بعد ويخفض الإجمالي',
      (tester) async {
    final pumped = await pumpCheckout(
      tester,
      customerMobile: '01001234567',
      loyaltyPercent: 10,
    );
    final fixture = pumped.fixture;
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );

    // 10% من 4000 = 400؛ الإجمالي 3600.
    expect(find.text('خصم الولاء (10%) — قبل الخصم'), findsOneWidget);
    expect(find.text('خصم الولاء'), findsOneWidget);
    expect(find.text('مبلغ اللعب بعد الخصم'), findsOneWidget);
    expect(
      find.text('تأكيد وإنهاء الجلسة — 36.00 EGP'),
      findsOneWidget,
    );

    await confirm(tester);

    final invoice = await sessions.invoiceForSession(pumped.sessionId);
    expect(invoice, isNotNull);
    expect(invoice!.loyaltyDiscountPiasters, 400);
    expect(invoice.customerMobile, '01001234567');
    expect(invoice.totalAmount, 3600);

    final customer =
        await CustomerRepository(fixture.database).findByMobile('01001234567');
    expect(customer!.totalDiscountPiasters, 400);

    await finish(tester, fixture, pumped.container);
  });

  testWidgets('نطاق الإجمالي يحسب الخصم على اللعب + الطلبات',
      (tester) async {
    final pumped = await pumpCheckout(
      tester,
      customerMobile: '01001234567',
      loyaltyPercent: 10,
      loyaltyScope: LoyaltyDiscountScope.total,
      withOrder: true,
    );
    final fixture = pumped.fixture;
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );

    // الأساس 4000 + 500 (شاي) = 4500؛ الخصم 450؛ الإجمالي 4050.
    expect(
      find.text('تأكيد وإنهاء الجلسة — 40.50 EGP'),
      findsOneWidget,
    );

    await confirm(tester);

    final invoice = await sessions.invoiceForSession(pumped.sessionId);
    expect(invoice, isNotNull);
    expect(invoice!.loyaltyDiscountPiasters, 450);
    expect(invoice.totalAmount, 4050);

    await finish(tester, fixture, pumped.container);
  });

  testWidgets('الولاء مع الوقت الإضافي: الخصم يشمل الأساسي + الزيادة',
      (tester) async {
    final pumped = await pumpCheckout(
      tester,
      startedMinutesAgo: 120,
      customerMobile: '01001234567',
      loyaltyPercent: 10,
    );
    final fixture = pumped.fixture;
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );

    // تحصيل: (4000 + 6000) − 1000 = 9000.
    expect(
      find.text('تأكيد وإنهاء الجلسة — 90.00 EGP'),
      findsOneWidget,
    );

    // إعفاء: 4000 − 400 = 3600 — الزيادة المعفاة لا تُخصم ولا تُحصَّل.
    await tester.tap(find.text('إعفاء من الوقت الإضافي'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.text('تأكيد وإنهاء الجلسة — 36.00 EGP'),
      findsOneWidget,
    );

    // إعادة التحصيل تعيد المطلوب إلى 9000.
    await tester.tap(find.textContaining('تحصيل الوقت الإضافي (60 دقيقة'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.text('تأكيد وإنهاء الجلسة — 90.00 EGP'),
      findsOneWidget,
    );

    await confirm(tester);

    final invoice = await sessions.invoiceForSession(pumped.sessionId);
    expect(invoice, isNotNull);
    expect(invoice!.playAmount, 10000);
    expect(invoice.basePlayAmount, 4000);
    expect(invoice.overtimeMinutes, 60);
    expect(invoice.overtimeAmountPiasters, 6000);
    expect(invoice.overtimeCharged, isTrue);
    expect(invoice.loyaltyDiscountPiasters, 1000);
    expect(invoice.totalAmount, 9000);

    await finish(tester, fixture, pumped.container);
  });

  testWidgets('جلسة بلا وقت إضافي وبلا عميل: شاشة الدفع كما قبل بلا اختيار',
      (tester) async {
    final pumped = await pumpCheckout(tester);
    final fixture = pumped.fixture;

    expect(find.text('مبلغ اللعب'), findsOneWidget);
    expect(find.text('تحصيل الوقت الإضافي'), findsNothing);
    expect(find.text('إعفاء من الوقت الإضافي'), findsNothing);
    expect(find.text('خصم الولاء'), findsNothing);
    expect(
      find.text('تأكيد وإنهاء الجلسة — 40.00 EGP'),
      findsOneWidget,
    );

    await finish(tester, fixture, pumped.container);
  });
}
