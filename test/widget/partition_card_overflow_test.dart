import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/partitions/partitions_screen.dart';
import 'package:playhub_manager/src/providers.dart';

import '../helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('سطر مبالغ طويل يبقى داخل البطاقة في أضيق عرض',
      (tester) async {
    final fixture = await TestFixtures.create(partitions: 1);
    final database = fixture.database;
    final sessions = SessionRepository(
      appDatabase: database,
      pricing: const PricingService(),
    );
    final partitions = await fixture.partitions();
    await sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.fixed,
      effectiveRate: 6000,
      config: testPricing(),
      fixedMinutes: 60,
      fixedAmount: 12345678,
    );

    tester.view.physicalSize = const Size(500, 800);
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
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: PartitionsScreen(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('لعب 123,456.78 EGP • طلبات 0.00 EGP'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await fixture.close();
  });
}
