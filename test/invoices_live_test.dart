import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/invoices/invoices_providers.dart';
import 'package:playhub_manager/src/features/invoices/invoices_screen.dart';
import 'package:playhub_manager/src/providers.dart';

import 'helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('فاتورة جديدة تظهر في القائمة بلا إعادة تشغيل',
      (tester) async {
    final fixture = await TestFixtures.create();
    final database = fixture.database;
    final sessions = SessionRepository(
      appDatabase: database,
      pricing: const PricingService(),
    );
    final partitions = await fixture.partitions();

    Future<String> checkoutOnce() async {
      final sessionId = await sessions.startSession(
        partitionId: partitions.first.id,
        employeeId: null,
        sessionType: SessionType.fixed,
        effectiveRate: 6000,
        config: testPricing(),
        fixedMinutes: 60,
        fixedAmount: 6000,
      );
      final invoice = await sessions.endSessionAndInvoice(
        sessionId: sessionId,
        discountAmount: 0,
        paymentMethod: PaymentMethod.cash,
        cashAmount: 6000,
        electronicAmount: 0,
        invoicePrefix: 'PH',
      );
      return invoice.invoiceNumber;
    }

    final firstNumber = await checkoutOnce();

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: InvoicesScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('فاتورة $firstNumber'), findsOneWidget);
    expect(find.textContaining('فاتورة PH-'), findsOneWidget);

    // فاتورة ثانية من مسار الدفع نفسه، ثم إبطال المزوّد كما يفعل الدفع.
    final secondNumber = await checkoutOnce();
    container.invalidate(invoicesProvider);
    await tester.pumpAndSettle();

    expect(find.text('فاتورة $firstNumber'), findsOneWidget);
    expect(find.text('فاتورة $secondNumber'), findsOneWidget);
    expect(find.textContaining('فاتورة PH-'), findsNWidgets(2));

    await tester.pumpWidget(const SizedBox());
    await fixture.close();
  });
}
