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

  Future<AppDatabase> pumpLogin(WidgetTester tester) async {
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
    return database;
  }

  testWidgets('شاشة الدخول تعرض بطاقة الدخول وزر الـ PIN',
      (tester) async {
    final database = await pumpLogin(tester);

    expect(find.text('PlayHub Manager'), findsOneWidget);
    expect(find.text('سجل دخولك للمتابعة'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('دخول'), findsOneWidget);
    expect(find.text('دخول برقم الموظف PIN'), findsOneWidget);
    expect(find.text('تذكرني'), findsOneWidget);
    expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
    // الشريط السفلي: الإصدار.
    expect(find.textContaining('1.0.5'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('الضغط على دخول بحقول فارغة يبقي المستخدم على الشاشة',
      (tester) async {
    final database = await pumpLogin(tester);

    await tester.tap(find.text('دخول'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('PlayHub Manager'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('زر الـ PIN يبدّل البطاقة إلى وضع رقم الموظف',
      (tester) async {
    final database = await pumpLogin(tester);

    await tester.ensureVisible(find.text('دخول برقم الموظف PIN'));
    // لا نستخدم pumpAndSettle هنا: حركة اليد العائمة متكررة بلا نهاية.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('دخول برقم الموظف PIN'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('سجل دخولك للمتابعة'), findsOneWidget);
    expect(find.text('رقم الموظف (PIN)'), findsOneWidget);
    expect(find.text('دخول بالـ PIN'), findsOneWidget);
    expect(find.text('الدخول بكلمة المرور'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}
