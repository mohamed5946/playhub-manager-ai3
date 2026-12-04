import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/migrations.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';

import 'helpers/test_fixtures.dart';

void main() {
  test('قاعدة جديدة تحمل عمود tendered_amount وإصدار المخطط 7', () async {
    final database = await AppDatabase.openInMemory();
    expect(currentSchemaVersion, 7);

    final rows = await database.database.rawQuery('PRAGMA user_version');
    expect(rows.first.values.first, 7);

    final columns = await database.database.rawQuery(
      "SELECT name FROM pragma_table_info('invoices')",
    );
    final names = columns.map((row) => row['name'] as String).toList();
    expect(names, contains('tendered_amount'));

    await database.close();
  });

  test('المبلغ المقدَّم يُحفظ في الفاتورة ويُحسب الباقي', () async {
    final fixture = await TestFixtures.create();
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );
    final partitions = await fixture.partitions();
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
      additionalAmount: 0,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 6000,
      electronicAmount: 0,
      tenderedAmount: 10000,
      invoicePrefix: 'PH',
      frozenPlayAmount: 6000,
      frozenExtrasTotal: 0,
    );

    expect(invoice.totalAmount, 6000);
    expect(invoice.tenderedAmount, 10000);
    expect(invoice.changeDue, 4000);

    // إعادة قراءتها من القاعدة تحمل نفس القيم.
    final again = await sessions.invoiceForSession(sessionId);
    expect(again?.tenderedAmount, 10000);
    expect(again?.changeDue, 4000);

    await fixture.close();
  });

  test('بلا مبلغ مقدَّم الباقي صفر', () async {
    final fixture = await TestFixtures.create();
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );
    final partitions = await fixture.partitions();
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
      paymentMethod: PaymentMethod.electronic,
      cashAmount: 0,
      electronicAmount: 6000,
      invoicePrefix: 'PH',
      frozenPlayAmount: 6000,
      frozenExtrasTotal: 0,
    );
    expect(invoice.tenderedAmount, isNull);
    expect(invoice.changeDue, 0);
    await fixture.close();
  });
}
