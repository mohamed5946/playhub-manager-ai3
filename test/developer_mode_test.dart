import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/features/auth/auth_state.dart';
import 'package:playhub_manager/src/features/records/records_screen.dart';
import 'package:playhub_manager/src/features/settings/settings_providers.dart';
import 'package:playhub_manager/src/features/settings/tabs/security_tab.dart';
import 'package:playhub_manager/src/providers.dart';

class _SignedInAuthController extends AuthController {
  _SignedInAuthController(this.signedInUser);

  final User signedInUser;

  @override
  Future<AuthState> build() async => AuthState(user: signedInUser);
}

Future<User> _seed(
  AppDatabase database,
  String username,
  UserRole role,
) async {
  final users = UserRepository(database);
  final id = await users.createUser(
    username: username,
    displayName: username,
    role: role,
    passwordHash: 'hash',
    mustChangePassword: false,
  );
  return (await users.findById(id))!;
}

Future<ProviderContainer> _container(
  AppDatabase database,
  User user,
) async {
  final container = ProviderContainer(
    overrides: <Override>[
      appDatabaseProvider.overrideWithValue(database),
      authControllerProvider
          .overrideWith(() => _SignedInAuthController(user)),
    ],
  );
  await container.read(authControllerProvider.future);
  return container;
}

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('وضع المطور مغلق افتراضيًا: السجلات نشاط فقط بلا تبويبات',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final owner = await _seed(database, 'admin', UserRole.owner);
    final container = await _container(database, owner);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: RecordsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TabBar), findsNothing);
    expect(find.text('السجل التشخيصي'), findsNothing);
    expect(find.text('سجل التدقيق'), findsNothing);
    expect(find.text('نشاط الموظفين'), findsNothing);
    expect(find.text('0 إجراء في الفترة'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('وضع المطور مفتوح (مالك): التبويبات الثلاث تظهر',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final owner = await _seed(database, 'admin', UserRole.owner);
    await SettingsRepository(database).write('developer_mode', '1');
    final container = await _container(database, owner);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: RecordsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TabBar), findsOneWidget);
    expect(find.text('السجل التشخيصي'), findsOneWidget);
    expect(find.text('سجل التدقيق'), findsOneWidget);
    expect(find.text('نشاط الموظفين'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('المدير والكاشير لا يريان خانة وضع المطور أبدًا',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final manager = await _seed(database, 'manager1', UserRole.manager);
    final container = await _container(database, manager);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: SecurityTab()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('وضع المطور'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('تبديل المالك لوضع المطور يكتب المفتاح ويُسجَّل في التدقيق',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final owner = await _seed(database, 'admin', UserRole.owner);
    final container = await _container(database, owner);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: SecurityTab()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('وضع المطور'), findsOneWidget);
    final checkbox = find.byType(Checkbox).last;
    await tester.ensureVisible(checkbox);
    await tester.pumpAndSettle();
    await tester.tap(checkbox);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 1)),
    );
    await tester.pumpAndSettle();

    final settings = SettingsRepository(database);
    expect(await settings.read('developer_mode'), '1');
    expect(
      container.read(developerModeProvider).valueOrNull,
      isTrue,
    );
    final auditRows = await database.database.query(
      'audit_log',
      where: 'action = ?',
      whereArgs: const <Object?>['تغيير وضع المطور'],
    );
    expect(auditRows.length, 1);
    expect(auditRows.first['details'], 'وضع المطور: تشغيل');

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}
