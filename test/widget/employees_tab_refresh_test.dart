import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/features/settings/tabs/employees_tab.dart';
import 'package:playhub_manager/src/providers.dart';

import '../helpers/fake_password_service.dart';
import '../helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('إنشاء موظف يظهر في القائمة فورًا بلا إعادة تشغيل',
      (tester) async {
    final fixture = await TestFixtures.create();
    final database = fixture.database;

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
        passwordServiceProvider.overrideWithValue(FakePasswordService()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: EmployeesTab()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // موظف الاختبار المزروع يظهر؛ مصطفى ليس في القائمة بعد.
    expect(find.text('موظف الاختبار'), findsOneWidget);
    expect(find.text('Mostafa'), findsNothing);

    await tester.tap(find.text('إنشاء حساب موظف'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(4));
    await tester.enterText(fields.at(0), 'mostafa');
    await tester.enterText(fields.at(1), 'Mostafa');
    await tester.enterText(fields.at(2), 'TempPass123');
    await tester.tap(find.text('إنشاء الحساب'));
    await tester.pumpAndSettle();

    expect(find.text('Mostafa'), findsOneWidget);
    expect(find.text('موظف الاختبار'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await fixture.close();
  });
}
