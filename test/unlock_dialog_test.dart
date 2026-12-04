import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/password_service.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/providers.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  late AppDatabase database;
  late ProviderContainer container;
  late int managerId;
  late int cashierId;
  late int formerManagerId;

  setUp(() async {
    database = await AppDatabase.openInMemory();
    final passwords = PasswordService();
    final users = UserRepository(database);
    await users.saveAdminPassword(
      await passwords.hash('AdminPass123'),
    );
    await users.createUser(
      username: 'admin',
      displayName: 'المالك',
      role: UserRole.owner,
      passwordHash: await passwords.hash('OwnerPass123'),
      mustChangePassword: false,
    );
    managerId = await users.createUser(
      username: 'manager1',
      displayName: 'المدير',
      role: UserRole.manager,
      passwordHash: await passwords.hash('ManagerPass123'),
      mustChangePassword: false,
    );
    cashierId = await users.createUser(
      username: 'mostafa',
      displayName: 'Mostafa',
      role: UserRole.cashier,
      passwordHash: await passwords.hash('CashierPass123'),
      mustChangePassword: false,
    );
    formerManagerId = await users.createUser(
      username: 'oldmanager',
      displayName: 'مدير سابق',
      role: UserRole.manager,
      passwordHash: await passwords.hash('OldPass123'),
      mustChangePassword: false,
    );
    await users.updateUser(formerManagerId, isActive: false);

    container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
      ],
    );
    await container.read(authControllerProvider.future);
    final signedIn = await container
        .read(authControllerProvider.notifier)
        .signIn('admin', 'OwnerPass123');
    expect(signedIn.success, isTrue);
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  test('اسم مدير + كلمة مروره الصحيحة يفتحان الإعدادات', () async {
    final notifier = container.read(authControllerProvider.notifier);
    final result = await notifier.unlockSettings(managerId, 'ManagerPass123');

    expect(result.success, isTrue);
    expect(
      container.read(authControllerProvider).valueOrNull?.settingsUnlocked,
      isTrue,
    );
  });

  test('كلمة مرور خاطئة وحساب مقفل ومعطّل وكاشير يرجعون الخطأ العام نفسه',
      () async {
    const generic = 'اسم أو كلمة مرور غير صحيحة';
    final notifier = container.read(authControllerProvider.notifier);

    final wrong = await notifier.unlockSettings(managerId, 'WrongPass123');
    expect(wrong.success, isFalse);
    expect(wrong.message, generic);

    final cashier = await notifier.unlockSettings(cashierId, 'CashierPass123');
    expect(cashier.success, isFalse);
    expect(cashier.message, generic);

    final former =
        await notifier.unlockSettings(formerManagerId, 'OldPass123');
    expect(former.success, isFalse);
    expect(former.message, generic);

    final unknown = await notifier.unlockSettings(99999, 'Whatever123');
    expect(unknown.success, isFalse);
    expect(unknown.message, generic);
  });

  test('5 محاولات فاشلة تقفل الحساب 15 دقيقة حتى بكلمة المرور الصحيحة',
      () async {
    final notifier = container.read(authControllerProvider.notifier);
    for (var i = 0; i < 5; i++) {
      final attempt = await notifier.unlockSettings(managerId, 'WrongPass123');
      expect(attempt.success, isFalse);
    }

    final locked = await UserRepository(database).findById(managerId);
    expect(locked!.isLocked, isTrue);

    final correct = await notifier.unlockSettings(managerId, 'ManagerPass123');
    expect(correct.success, isFalse);
    expect(correct.message, 'اسم أو كلمة مرور غير صحيحة');
  });

  test('نجاح الفتح يصفّر عدّاد المحاولات الفاشلة', () async {
    final notifier = container.read(authControllerProvider.notifier);
    await notifier.unlockSettings(managerId, 'WrongPass123');
    await notifier.unlockSettings(managerId, 'WrongPass123');
    final result = await notifier.unlockSettings(managerId, 'ManagerPass123');
    expect(result.success, isTrue);

    final user = await UserRepository(database).findById(managerId);
    expect(user!.failedAttempts, 0);
    expect(user.lockedUntil, isNull);
  });
}
