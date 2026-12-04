import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/app/home_shell.dart';
import 'package:playhub_manager/src/core/app_theme.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/features/auth/auth_state.dart';
import 'package:playhub_manager/src/providers.dart';

import '../helpers/fake_password_service.dart';

class _SignedInAuthController extends AuthController {
  _SignedInAuthController(this.signedInUser);

  final User signedInUser;

  @override
  Future<AuthState> build() async => AuthState(
        user: signedInUser,
        passwordChangeRequired: signedInUser.mustChangePassword,
      );
}

bool _cairoLoaded = false;

/// خط Cairo يُحمَّل في الاختبار قبل الرسم — بدونه يقع النص العربي على
/// خط الاحتياطي الأوسع فينكسر سطر وسيلة إيضاح الدونات (5.2px) رغم أنه
/// سليم في البرنامج الحقيقي (لقطة 02-dashboard من v1.0.4).
Future<void> _ensureCairoLoaded() async {
  if (_cairoLoaded) {
    return;
  }
  final loader = FontLoader('Cairo');
  loader.addFont(rootBundle.load('assets/fonts/Cairo.ttf'));
  await loader.load();
  _cairoLoaded = true;
}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  AppDatabase database,
  User user,
) async {
  await _ensureCairoLoaded();
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final container = ProviderContainer(
    overrides: <Override>[
      appDatabaseProvider.overrideWithValue(database),
      authControllerProvider
          .overrideWith(() => _SignedInAuthController(user)),
      passwordServiceProvider.overrideWithValue(FakePasswordService()),
    ],
  );
  // سمة البرنامج تُسقط Cairo من أنماط الجسم (copyWith بعد apply)،
  // فيعرض الاختبار بخط الاحتياطي العريض على لينكس بينما البرنامج الحقيقي
  // على ويندوز يعرض بخط النظام الأضيق (لقطة 02-dashboard من v1.0.4 تثبت
  // أن سطر وسيلة الإيضاح سليم هناك). نعيد Cairo لأنماط النص في سمة
  // الاختبار فقط ليقيس الاختبار بعرض الخط الحقيقي.
  final theme = AppTheme.build();
  final testTheme = theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamily: 'Cairo'),
  );
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: testTheme,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: HomeShell(),
        ),
      ),
    ),
  );
  await container.read(authControllerProvider.future);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
  return container;
}

Future<User> _seedUser(AppDatabase database) async {
  final users = UserRepository(database);
  final id = await users.createUser(
    username: 'mostafa',
    displayName: 'Mostafa',
    role: UserRole.cashier,
    passwordHash: 'hash',
    mustChangePassword: true,
  );
  return (await users.findById(id))!;
}

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('الدخول الأول يظهر نافذة صغيرة فوق البرنامج العادي',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final user = await _seedUser(database);
    final container = await _pump(tester, database, user);

    // الهيكل العادي ظاهر خلف النافذة، والنافذة نفسها صغيرة.
    expect(find.text('غيّر كلمة المرور'), findsOneWidget);
    expect(find.text('كلمة المرور الجديدة'), findsOneWidget);
    expect(find.text('تأكيد كلمة المرور'), findsOneWidget);
    expect(find.text('حفظ والدخول'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await database.close();
  });

  testWidgets('الحفظ بكلمة مرور صالحة يغلق النافذة ويلغي الإجبار',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final user = await _seedUser(database);
    final container = await _pump(tester, database, user);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), 'NewPass123');
    await tester.enterText(fields.at(2), 'NewPass123');
    await tester.tap(find.text('حفظ والدخول'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('غيّر كلمة المرور'), findsNothing);
    final updated = await UserRepository(database).findById(user.id);
    expect(updated!.mustChangePassword, isFalse);
    expect(
      container.read(authControllerProvider).valueOrNull?.passwordChangeRequired,
      isFalse,
    );

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await database.close();
  });

  testWidgets('عدم التطابق وكلمة المرور القصيرة مرفوضتان داخل النافذة',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final user = await _seedUser(database);
    final container = await _pump(tester, database, user);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), 'NewPass123');
    await tester.enterText(fields.at(2), 'OtherPass123');
    await tester.tap(find.text('حفظ والدخول'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('كلمتا المرور غير متطابقتين'), findsOneWidget);

    await tester.enterText(fields.at(1), 'short');
    await tester.enterText(fields.at(2), 'short');
    await tester.tap(find.text('حفظ والدخول'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('يجب ألا تقل عن 8 أحرف'), findsOneWidget);
    expect(find.text('غيّر كلمة المرور'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await database.close();
  });
}
