import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/features/invoices/invoices_screen.dart';
import 'package:playhub_manager/src/providers.dart';

import 'helpers/test_fixtures.dart';

Future<void> _seedInvoice(
  AppDatabase database,
  String number,
  DateTime createdAt,
) async {
  await database.database.insert('invoices', <String, Object?>{
    'invoice_number': number,
    'play_amount': 1000,
    'total_amount': 1000,
    'payment_method': 'cash',
    'cash_amount': 1000,
    'created_at': createdAt.toIso8601String(),
  });
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  AppDatabase database,
) async {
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
  return container;
}

Future<void> _choosePeriod(WidgetTester tester, String label) async {
  await tester.tap(find.text('الفترة'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('الافتراضي شهر ثم يوم/أسبوع يضيّقان القائمة', (tester) async {
    final fixture = await TestFixtures.create();
    final database = fixture.database;
    final now = DateTime.now();
    await _seedInvoice(database, 'PH-00001', now);
    await _seedInvoice(
      database,
      'PH-00002',
      now.subtract(const Duration(days: 3)),
    );
    await _seedInvoice(
      database,
      'PH-00003',
      now.subtract(const Duration(days: 40)),
    );

    await _pump(tester, database);

    // الافتراضي شهر: فاتورتا الشهر تظهران، والأقدم لا.
    expect(find.text('فاتورة PH-00001'), findsOneWidget);
    expect(find.text('فاتورة PH-00002'), findsOneWidget);
    expect(find.text('فاتورة PH-00003'), findsNothing);

    // أسبوع: الاثنتان داخل الأسبوع.
    await _choosePeriod(tester, 'أسبوع');
    expect(find.text('فاتورة PH-00001'), findsOneWidget);
    expect(find.text('فاتورة PH-00002'), findsOneWidget);

    // يوم: فاتورة اليوم فقط، وأيقونة التقويم تظهر بجانب الفلتر.
    await _choosePeriod(tester, 'يوم');
    expect(find.text('فاتورة PH-00001'), findsOneWidget);
    expect(find.text('فاتورة PH-00002'), findsNothing);
    expect(find.byIcon(Icons.calendar_month_outlined), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await fixture.close();
  });

  testWidgets('فترة بلا فواتير تعرض نص الحالة الفارغة', (tester) async {
    final fixture = await TestFixtures.create();
    final database = fixture.database;
    await _seedInvoice(
      database,
      'PH-00001',
      DateTime.now().subtract(const Duration(days: 40)),
    );

    await _pump(tester, database);

    expect(find.text('لا توجد فواتير في هذه الفترة'), findsOneWidget);
    expect(find.text('فاتورة PH-00001'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await fixture.close();
  });
}
