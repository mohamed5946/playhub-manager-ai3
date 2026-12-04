import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/invoice.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/session.dart';
import 'package:playhub_manager/src/data/models/session_status.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/checkout/invoice_receipt.dart';

import 'helpers/test_fixtures.dart';

Invoice _invoice({int? durationMinutes}) => Invoice(
      id: 1,
      invoiceNumber: 'PH-00001',
      playAmount: 6000,
      extrasAmount: 0,
      additionalAmount: 0,
      discountAmount: 0,
      totalAmount: 6000,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 6000,
      electronicAmount: 0,
      createdAt: DateTime(2026, 12, 4, 10, 30),
      durationMinutes: durationMinutes,
    );

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('الإيصال يعرض سطر المدة بالدقائق المحاسَب عليها',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: InvoiceReceipt(
              invoice: _invoice(durationMinutes: 42),
              items: const [],
              shopName: 'PlayHub',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('المدة: 42 دقيقة'), findsOneWidget);
  });

  testWidgets('بلا مدة يُحذف سطر المدة من الإيصال', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: InvoiceReceipt(
              invoice: _invoice(),
              items: const [],
              shopName: 'PlayHub',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('المدة:'), findsNothing);
  });

  test('إنهاء الجلسة يحفظ مدتها في الفاتورة', () async {
    final fixture = await TestFixtures.create();
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );
    final partitions = await fixture.partitions();
    final startedAt = DateTime(2026, 12, 4, 10, 30);
    final asOf = startedAt.add(const Duration(minutes: 30));
    final sessionId = await fixture.database.database.insert(
      'sessions',
      <String, Object?>{
        'partition_id': partitions.first.id,
        'session_type': SessionType.payAsYouPlay.name,
        'status': 'running',
        'started_at': startedAt.toIso8601String(),
        'paused_seconds': 0,
        'rate_snapshot': 6000,
        'rounding_snapshot': 'perMinute',
        'min_minutes_snapshot': 0,
        'min_amount_snapshot': 0,
        'play_amount': 0,
        'extras_amount': 0,
        'discount_amount': 0,
        'total_amount': 0,
        'players_count': 1,
        'created_at': startedAt.toIso8601String(),
        'updated_at': startedAt.toIso8601String(),
      },
    );

    final invoice = await sessions.endSessionAndInvoice(
      sessionId: sessionId,
      discountAmount: 0,
      paymentMethod: PaymentMethod.cash,
      cashAmount: 3000,
      electronicAmount: 0,
      invoicePrefix: 'PH',
      asOf: asOf,
    );

    expect(invoice.durationMinutes, 30);
    expect(invoice.playAmount, 3000);

    final again = await sessions.invoiceForSession(sessionId);
    expect(again?.durationMinutes, 30);

    await fixture.close();
  });

  test('مدة فاتورة قديمة تُشتق من جلستها المنتهية', () async {
    final fixture = await TestFixtures.create();
    final sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );
    final endedAt = DateTime(2026, 12, 4, 11, 0);
    final session = Session(
      id: 99,
      partitionId: 1,
      sessionType: SessionType.payAsYouPlay,
      status: SessionStatus.ended,
      startedAt: DateTime(2026, 12, 4, 10, 30),
      endedAt: endedAt,
      rateSnapshot: 6000,
      roundingSnapshot: 'perMinute',
      minMinutesSnapshot: 0,
      minAmountSnapshot: 0,
      pausedSeconds: 0,
      playAmount: 3000,
      extrasAmount: 0,
      discountAmount: 0,
      totalAmount: 3000,
      playersCount: 1,
    );

    final charge = sessions.liveCharge(session, now: endedAt);
    expect(charge.billedMinutes, 30);

    await fixture.close();
  });
}
