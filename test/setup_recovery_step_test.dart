import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/password_service.dart';
import 'package:playhub_manager/src/data/services/recovery_service.dart';
import 'package:playhub_manager/src/features/auth/first_run_setup_screen.dart';
import 'package:playhub_manager/src/providers.dart';

/// الإعداد الأولي — الخطوة الرابعة: الكود المتغيّر يُعرض مرة واحدة.
void main() {
  SqliteInitializer.initialize(useIsolate: false);

  /// ضخّ زمن الاختبار مع مرور وقت حقيقي — تشفير Argon2id يحتاج
  /// وقتًا فعليًا، والساعة المزيفة وحدها تُسقطه بخطأ المهلة.
  Future<void> settle(WidgetTester tester, {int rounds = 8}) async {
    for (var round = 0; round < rounds; round++) {
      await tester.pump(const Duration(milliseconds: 250));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
    }
  }

  testWidgets('الإعداد يعرض الكود المتغيّر مرة واحدة في الخطوة الأخيرة',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final database = await AppDatabase.openInMemory();
    addTearDown(database.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: FirstRunSetupScreen(),
          ),
        ),
      ),
    );
    await settle(tester);

    // الخطوة 0: باسورد الأدمن.
    expect(find.text('إنشاء باسورد الأدمن'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'باسورد الأدمن').first,
      'AdminPass123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'تأكيد باسورد الأدمن').first,
      'AdminPass123',
    );
    await tester.tap(find.text('التالي'));
    await settle(tester, rounds: 4);

    // الخطوة 1: عدد الـ Partitions وسعر الساعة.
    expect(find.text('عدد الـ Partitions وسعر الساعة'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'سعر ساعة اللعب الفردي (EGP)').first,
      '60',
    );
    await tester.tap(find.text('التالي'));
    await settle(tester, rounds: 4);

    // الخطوة 2: حساب المالك.
    expect(find.text('حساب المالك'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'اسم مستخدم المالك').first,
      'admin',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'كلمة مرور المالك').first,
      'AdminPass123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'تأكيد كلمة مرور المالك').first,
      'AdminPass123',
    );
    await tester.tap(find.text('التالي'));
    await settle(tester, rounds: 4);

    // الخطوة 3: أكواد الاستعادة — الكود المتغيّر ظاهر مرة واحدة.
    expect(find.text('أكواد استعادة كلمة المرور'), findsOneWidget);
    final codeFinder = find.byKey(const Key('variable-recovery-code'));
    expect(codeFinder, findsOneWidget);
    final shownCode = tester.widget<SelectableText>(codeFinder).data ?? '';
    expect(
      RegExp(r'^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$')
          .hasMatch(shownCode),
      isTrue,
    );
    expect(find.text('الكود الرئيسي للاستعادة (اختياري)'), findsOneWidget);

    // إنهاء الإعداد — الكود المعروض هو المخزّن كبصمة.
    await tester.tap(find.text('إنهاء الإعداد'));
    final users = UserRepository(database);
    User? owner;
    for (var round = 0; round < 40; round++) {
      await settle(tester, rounds: 1);
      owner = await tester.runAsync<User?>(
        () => users.findByUsername('admin'),
      );
      if (owner != null) {
        break;
      }
    }
    expect(owner, isNotNull);

    final rows = await database.database.query(
      'security_codes',
      where: 'kind = ?',
      whereArgs: const <Object?>['variable_recovery'],
    );
    expect(rows.length, 1);
    final storedHash = rows.first['code_hash'] as String?;
    expect(storedHash, isNotNull);
    expect(storedHash, isNot(contains(shownCode)));
    // البصمة مخزّنة على الصيغة الموحّدة (بلا شرطات) — التحقق يوحّد أولًا.
    // التحقق نفسه داخل runAsync: مؤقتات Argon2id لا تعمل في
    // الساعة المزيفة للاختبار.
    final verified = await tester.runAsync<bool>(
      () => PasswordService().verify(
        RecoveryService.normalizeCode(shownCode),
        storedHash!,
      ),
    );
    expect(verified, isTrue);

    await tester.pumpWidget(const SizedBox());
  });
}
