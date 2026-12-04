import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/repositories/customer_repository.dart';
import 'package:playhub_manager/src/features/partitions/start_session_sheet.dart';
import 'package:playhub_manager/src/providers.dart';

import '../helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  Future<ProviderContainer> pumpSheet(
    WidgetTester tester,
    TestFixtures fixture,
  ) async {
    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(fixture.database),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: StartSessionSheet(partitionId: 1, effectiveRate: 6000),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return container;
  }

  testWidgets('كتابة جوال عميل عائد تملأ اسمه وتظهر زياراته', (tester) async {
    final fixture = await TestFixtures.create();
    addTearDown(fixture.close);
    await CustomerRepository(fixture.database).recordVisit(
      mobile: '01001234567',
      name: 'أحمد',
    );

    await pumpSheet(tester, fixture);

    // حقلا الاسم والجوال — الجوال الثاني.
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(1), '01001234567');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('عميل عائد — 1 زيارة'), findsOneWidget);
    final nameField = tester.widget<TextField>(fields.at(0));
    expect(nameField.controller?.text, 'أحمد');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('كتابة جوال جديد تظهر أنه سيُسجَّل ولا تملأ الاسم', (tester) async {
    final fixture = await TestFixtures.create();
    addTearDown(fixture.close);

    await pumpSheet(tester, fixture);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '01111111111');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('عميل عائد — 1 زيارة'), findsNothing);
    expect(
      find.text('عميل جديد — سيُسجَّل في برنامج الولاء بهذا الجوال.'),
      findsOneWidget,
    );
    final nameField = tester.widget<TextField>(fields.at(0));
    expect(nameField.controller?.text, '');

    await tester.pumpWidget(const SizedBox());
  });
}
