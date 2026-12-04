import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/password_service.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/providers.dart';

/// تغيير كلمة المرور عند أول دخول — بمسار دخول حقيقي.
///
/// اختبار نقي `test()` لا `testWidgets`: التشفير الحقيقي (Argon2id)
/// يشغّل Isolates لا تعود أبدًا داخل `testWidgets`.
void main() {
  SqliteInitializer.initialize(useIsolate: false);

  test('كلمة المرور الجديدة المطابقة للمؤقتة مرفوضة، والمختلفة تُقبل',
      () async {
    final database = await AppDatabase.openInMemory();
    addTearDown(database.close);
    final users = UserRepository(database);
    final hash = await PasswordService().hash('TempPass123');
    final id = await users.createUser(
      username: 'mostafa',
      displayName: 'Mostafa',
      role: UserRole.cashier,
      passwordHash: hash,
      mustChangePassword: true,
    );

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
      ],
    );
    addTearDown(container.dispose);
    final auth = container.read(authControllerProvider.notifier);

    final signIn = await auth.signIn('mostafa', 'TempPass123');
    expect(signIn.success, isTrue);
    expect(
      container.read(authControllerProvider).valueOrNull?.passwordChangeRequired,
      isTrue,
    );

    final same = await auth.changeFirstLoginPassword(
      'TempPass123',
      'TempPass123',
    );
    expect(same.success, isFalse);
    expect(same.message, 'كلمة المرور الجديدة مطابقة للحالية');

    final changed = await auth.changeFirstLoginPassword(
      'NewPass123',
      'NewPass123',
      displayName: 'Mostafa',
    );
    expect(changed.success, isTrue);
    final updated = await users.findById(id);
    expect(updated!.mustChangePassword, isFalse);
    expect(
      container.read(authControllerProvider).valueOrNull?.passwordChangeRequired,
      isFalse,
    );
    final auditRows = await database.database.query(
      'audit_log',
      where: 'action = ?',
      whereArgs: const <Object?>['تغيير كلمة مرور موظف'],
    );
    expect(auditRows.length, 1);
  });
}
