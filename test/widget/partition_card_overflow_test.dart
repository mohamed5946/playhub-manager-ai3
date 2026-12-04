import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/core/widgets/glass_card.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/partitions/partitions_screen.dart';
import 'package:playhub_manager/src/providers.dart';

import '../helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  /// يبني الشبكة مع جلسة ثابتة بمبلغ طويل، ويعيد البطاقة والسطر.
  Future<({TestFixtures fixture, ProviderContainer container})>
      pumpGrid(
    WidgetTester tester, {
    required double width,
    double textScaler = 1.0,
    int fixedAmount = 12345678,
    int partitions = 2,
  }) async {
    final fixture = await TestFixtures.create(partitions: partitions);
    final database = fixture.database;
    final sessions = SessionRepository(
      appDatabase: database,
      pricing: const PricingService(),
    );
    final parts = await fixture.partitions();
    await sessions.startSession(
      partitionId: parts.first.id,
      employeeId: null,
      sessionType: SessionType.fixed,
      effectiveRate: 6000,
      config: testPricing(),
      fixedMinutes: 60,
      fixedAmount: fixedAmount,
    );

    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScaler;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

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
    return (fixture: fixture, container: container);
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

  /// سطر المبالغ يبقى داخل حدود البطاقة (أفقيًا وعموديًا).
  void expectAmountsInsideCard(WidgetTester tester, String amountsText) {
    final amountsFinder = find.text(amountsText);
    expect(amountsFinder, findsOneWidget);
    final amountsRect = tester.getRect(amountsFinder);
    final cardRect = tester.getRect(
      find.ancestor(of: amountsFinder, matching: find.byType(GlassCard)),
    );
    expect(cardRect.contains(amountsRect.topLeft), isTrue);
    expect(cardRect.contains(amountsRect.bottomRight), isTrue);
    expect(tester.takeException(), isNull);
  }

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

  testWidgets('نافذة 900px مع تكبير الخط 1.3: سطر المبالغ داخل البطاقة',
      (tester) async {
    final pumped = await pumpGrid(tester, width: 900, textScaler: 1.3);
    expectAmountsInsideCard(tester, 'لعب 123,456.78 EGP • طلبات 0.00 EGP');
    await finish(tester, pumped.fixture, pumped.container);
  });

  testWidgets('تكبير الخط 1.3 في أضيق عرض: سطر المبالغ داخل البطاقة',
      (tester) async {
    final pumped = await pumpGrid(tester, width: 500, textScaler: 1.3);
    expectAmountsInsideCard(tester, 'لعب 123,456.78 EGP • طلبات 0.00 EGP');
    await finish(tester, pumped.fixture, pumped.container);
  });

  testWidgets('سطر مبالغ طويل جدًا مع تكبير الخط: يبقى داخل البطاقة',
      (tester) async {
    final pumped = await pumpGrid(
      tester,
      width: 500,
      textScaler: 1.3,
      fixedAmount: 9999999999,
    );
    expectAmountsInsideCard(
      tester,
      'لعب 99,999,999.99 EGP • طلبات 0.00 EGP',
    );
    await finish(tester, pumped.fixture, pumped.container);
  });
}
