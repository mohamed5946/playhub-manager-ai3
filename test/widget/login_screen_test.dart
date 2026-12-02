import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/features/auth/login_screen.dart';
import 'package:playhub_manager/src/providers.dart';

void main() {
  // داخل اختبارات الواجهة تعمل قاعدة البيانات في نفس العملية
  // حتى تُنجز العمليات ضمن زمن الاختبار.
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('شاشة الدخول تعرض حقلي اسم المستخدم وكلمة المرور',
      (tester) async {
    final database = await AppDatabase.openInMemory();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('تسجيل دخول الموظفين'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('دخول'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('الضغط على دخول بحقول فارغة يعرض رسالة تحقق', (tester) async {
    final database = await AppDatabase.openInMemory();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
        ],
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('دخول'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('اسم المستخدم مطلوب'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}
