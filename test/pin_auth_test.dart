import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/password_service.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/providers.dart';

import 'helpers/test_fixtures.dart';

void main() {
  late TestFixtures fixture;
  late ProviderContainer container;
  late PasswordService passwordService;

  setUp(() async {
    fixture = await TestFixtures.create();
    passwordService = PasswordService();
    container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(fixture.database),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await fixture.close();
  });

  Future<int> createUserWithPin({String? pin}) async {
    final users = UserRepository(fixture.database);
    final id = await users.createUser(
      username: 'cashier1',
      displayName: 'كاشير',
      role: UserRole.cashier,
      passwordHash: await passwordService.hash('Cashier-2026'),
    );
    if (pin != null) {
      await users.setPinHash(id, await passwordService.hash(pin));
    }
    return id;
  }

  test('الدخول برقم الموظف الصحيح ينجح', () async {
    await createUserWithPin(pin: '1234');

    final result = await container
        .read(authControllerProvider.notifier)
        .signInWithPin('cashier1', '1234');

    expect(result.success, isTrue);
    expect(
      container.read(authControllerProvider).valueOrNull?.user?.username,
      'cashier1',
    );
  });

  test('رقم الموظف الخاطئ يفشل ويسجّل محاولة فاشلة', () async {
    final id = await createUserWithPin(pin: '1234');

    final result = await container
        .read(authControllerProvider.notifier)
        .signInWithPin('cashier1', '9999');

    expect(result.success, isFalse);
    final user = await UserRepository(fixture.database).findById(id);
    expect(user!.failedAttempts, 1);
  });

  test('حساب بلا رقم موظف يرفض الدخول بالـ PIN', () async {
    await createUserWithPin();

    final result = await container
        .read(authControllerProvider.notifier)
        .signInWithPin('cashier1', '1234');

    expect(result.success, isFalse);
    expect(result.message, contains('PIN'));
  });

  test('إلغاء رقم الموظف يمنع الدخول به بعدها', () async {
    final id = await createUserWithPin(pin: '1234');
    await UserRepository(fixture.database).clearPinHash(id);

    final result = await container
        .read(authControllerProvider.notifier)
        .signInWithPin('cashier1', '1234');

    expect(result.success, isFalse);
  });
}
