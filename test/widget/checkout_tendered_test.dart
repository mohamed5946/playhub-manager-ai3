import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/partition_repository.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/checkout/checkout_screen.dart';
import 'package:playhub_manager/src/providers.dart';

import '../helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  /// جلسة ثابتة 60 جنيهًا + شاشة الدفع جاهزة.
  Future<({TestFixtures fixture, ProviderContainer container, int sessionId})>
      pumpCheckout(WidgetTester tester) async {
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
      fixedAmount: 6000,
    );

    // نافذة طويلة حتى تُبنى كل أقسام الشاشة بلا تمرير.
    tester.view.physicalSize = const Size(1280, 1200);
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
    for (var i = 0; i < 5; i++) {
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

  Future<void> enterCash(WidgetTester tester, String value) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'المبلغ المقدَّم نقديًا (EGP)'),
      value,
    );
    await tester.pump();
  }

  testWidgets('زر التأكيد يتبع المبلغ المكتوب لحظيًا', (tester) async {
    final pumped = await pumpCheckout(tester);
    expect(
      find.text('تأكيد وإنهاء الجلسة — 60.00 EGP'),
      findsOneWidget,
    );

    await enterCash(tester, '30');
    expect(
      find.text('تأكيد وإنهاء الجلسة — 30.00 EGP'),
      findsOneWidget,
    );

    // مختلط: مجموع الحقلين.
    await tester.tap(find.text('مختلط'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'نقدي (EGP)'),
      '20',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'إلكتروني (EGP)'),
      '10',
    );
    await tester.pump();
    expect(
      find.text('تأكيد وإنهاء الجلسة — 30.00 EGP'),
      findsOneWidget,
    );

    await finish(tester, pumped.fixture, pumped.container);
  });

  testWidgets('الدفع الناقص يعرض التحذير، و«تعديل المبلغ» يرجع للنموذج',
      (tester) async {
    final pumped = await pumpCheckout(tester);
    await enterCash(tester, '30');
    await tester.tap(find.text('تأكيد وإنهاء الجلسة — 30.00 EGP'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      find.text('المبلغ المدفوع أقل من المبلغ المطلوب'),
      findsOneWidget,
    );
    expect(find.text('المدفوع: 30.00 EGP'), findsOneWidget);
    expect(find.text('المطلوب: 60.00 EGP'), findsOneWidget);
    expect(find.text('المتبقي: 30.00 EGP'), findsOneWidget);

    await tester.tap(find.text('تعديل المبلغ'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('المبلغ المدفوع أقل من المبلغ المطلوب'),
      findsNothing,
    );
    // ما زال على النموذج — لم تُصدر فاتورة.
    expect(
      find.text('تأكيد وإنهاء الجلسة — 30.00 EGP'),
      findsOneWidget,
    );
    final sessions = SessionRepository(
      appDatabase: pumped.fixture.database,
      pricing: const PricingService(),
    );
    expect(
      await sessions.invoiceForSession(pumped.sessionId),
      isNull,
    );

    await finish(tester, pumped.fixture, pumped.container);
  });

  testWidgets('«متابعة رغم ذلك» تنهي الجلسة بفاتورة جزئية',
      (tester) async {
    final pumped = await pumpCheckout(tester);
    await enterCash(tester, '30');
    await tester.tap(find.text('تأكيد وإنهاء الجلسة — 30.00 EGP'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('متابعة رغم ذلك'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(
      find.text('تم إنهاء الجلسة وإصدار الفاتورة'),
      findsOneWidget,
    );
    // الإيصال يوضح المدفوع والمتبقي.
    expect(find.text('المتبقي'), findsOneWidget);

    final sessions = SessionRepository(
      appDatabase: pumped.fixture.database,
      pricing: const PricingService(),
    );
    final invoice = await sessions.invoiceForSession(pumped.sessionId);
    expect(invoice, isNotNull);
    expect(invoice!.totalAmount, 6000);
    expect(invoice.cashAmount, 3000);
    expect(invoice.tenderedAmount, 3000);
    expect(invoice.paidAmount, 3000);
    expect(invoice.remainingAmount, 3000);

    await finish(tester, pumped.fixture, pumped.container);
  });

  testWidgets('الدفع الإلكتروني ما زال يشترط المطابقة التامة',
      (tester) async {
    final pumped = await pumpCheckout(tester);
    await tester.tap(find.text('إلكتروني'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'المدفوع إلكترونيًا (EGP)'),
      '30',
    );
    await tester.pump();
    expect(
      find.text('تأكيد وإنهاء الجلسة — 30.00 EGP'),
      findsOneWidget,
    );
    await tester.tap(find.text('تأكيد وإنهاء الجلسة — 30.00 EGP'));
    await tester.pump();
    expect(
      find.textContaining('المبلغ الإلكتروني يجب أن يساوي الإجمالي'),
      findsOneWidget,
    );

    await finish(tester, pumped.fixture, pumped.container);
  });
}
