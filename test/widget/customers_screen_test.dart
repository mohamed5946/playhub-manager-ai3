import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/repositories/customer_repository.dart';
import 'package:playhub_manager/src/features/customers/customers_screen.dart';
import 'package:playhub_manager/src/providers.dart';

import '../helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('صفحة العملاء تعرض الزيارات وإجمالي الخصومات', (tester) async {
    final fixture = await TestFixtures.create();
    final customers = CustomerRepository(fixture.database);
    await customers.recordVisit(mobile: '01001234567', name: 'أحمد');
    await customers.recordVisit(mobile: '01001234567');
    await customers.addDiscount(mobile: '01001234567', amountPiasters: 650);
    await customers.recordVisit(mobile: '01111111111', name: 'سارة');

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(fixture.database),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(fixture.close);

    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: CustomersScreen(),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('عملاء برنامج الولاء (2)'), findsOneWidget);
    expect(find.text('أحمد'), findsOneWidget);
    expect(find.text('01001234567'), findsOneWidget);
    expect(find.text('2 زيارة'), findsOneWidget);
    expect(find.text('6.50 EGP'), findsOneWidget);
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('1 زيارة'), findsOneWidget);
    expect(find.text('0.00 EGP'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('صفحة العملاء الفارغة تعرض حالة فارغة', (tester) async {
    final fixture = await TestFixtures.create();
    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(fixture.database),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(fixture.close);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: CustomersScreen(),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('لا يوجد عملاء بعد'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
