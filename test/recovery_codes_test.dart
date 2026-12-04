import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/password_service.dart';
import 'package:playhub_manager/src/data/services/recovery_service.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/providers.dart';

/// كود الاستعادة المتغيّر والكود الرئيسي — بصمات Argon2id فقط،
/// بلا نص صريح في قاعدة البيانات.
void main() {
  SqliteInitializer.initialize(useIsolate: false);

  late AppDatabase database;
  late ProviderContainer container;
  late RecoveryService recovery;
  late String variableCode;

  const mainCode = 'MAINCODE1234';

  Future<void> seed() async {
    database = await AppDatabase.openInMemory();
    final users = UserRepository(database);
    await users.saveAdminPassword(
      await PasswordService().hash('AdminPass123'),
    );
    await users.createUser(
      username: 'owner',
      displayName: 'owner',
      role: UserRole.owner,
      passwordHash: await PasswordService().hash('OwnerPass123'),
      mustChangePassword: false,
    );
    container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
      ],
    );
    await container.read(authControllerProvider.future);
    recovery = container.read(recoveryServiceProvider);
    variableCode = await recovery.issueVariableCode();
    await recovery.setMainCode(mainCode);
  }

  setUp(seed);

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  Future<List<Map<String, Object?>>> auditRows(String action) =>
      database.database.query(
        'audit_log',
        where: 'action = ?',
        whereArgs: <Object?>[action],
      );

  test('الكود المتغيّر: يُستخدم مرة واحدة ثم يموت ويُصدر كود جديد',
      () async {
    final notifier = container.read(authControllerProvider.notifier);

    final verified = await notifier.verifyRecoveryCode(variableCode);
    expect(verified.success, isTrue);
    expect(verified.recoveryKind, RecoveryCodeKind.variable);

    final completed = await notifier.completeRecovery(
      kind: RecoveryCodeKind.variable,
      newPassword: 'NewOwnerPass1',
      confirmation: 'NewOwnerPass1',
    );
    expect(completed.success, isTrue);
    final newCode = completed.variableCode;
    expect(newCode, isNotNull);
    expect(newCode, isNot(variableCode));
    expect(
      RegExp(r'^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$')
          .hasMatch(newCode!),
      isTrue,
    );

    // الكود القديم مات.
    final retry = await notifier.verifyRecoveryCode(variableCode);
    expect(retry.success, isFalse);
    // والجديد يعمل.
    final retryNew = await notifier.verifyRecoveryCode(newCode);
    expect(retryNew.success, isTrue);
    expect(retryNew.recoveryKind, RecoveryCodeKind.variable);

    // كلمة المرور الجديدة تعمل والقديمة لا، بلا إجبار تغيير آخر.
    final owner =
        await UserRepository(database).findByUsername('owner');
    expect(owner, isNotNull);
    expect(
      await PasswordService().verify('NewOwnerPass1', owner!.passwordHash),
      isTrue,
    );
    expect(
      await PasswordService().verify('OwnerPass123', owner.passwordHash),
      isFalse,
    );
    expect(owner.mustChangePassword, isFalse);

    // التدقيق: محاولات + نجاح الاستعادة.
    expect((await auditRows('محاولة استعادة كلمة مرور')).isNotEmpty, isTrue);
    expect((await auditRows('استعادة كلمة مرور المالك')).length, 1);
  });

  test('الكود الرئيسي: يعمل مرارًا ويبقى صالحًا بعد الاستعادة', () async {
    final notifier = container.read(authControllerProvider.notifier);

    final first = await notifier.verifyRecoveryCode(mainCode);
    expect(first.success, isTrue);
    expect(first.recoveryKind, RecoveryCodeKind.main);

    final completed = await notifier.completeRecovery(
      kind: RecoveryCodeKind.main,
      newPassword: 'NewOwnerPass2',
      confirmation: 'NewOwnerPass2',
    );
    expect(completed.success, isTrue);
    expect(completed.variableCode, isNull);

    final second = await notifier.verifyRecoveryCode(mainCode);
    expect(second.success, isTrue);
    expect(second.recoveryKind, RecoveryCodeKind.main);
    final third = await notifier.verifyRecoveryCode(mainCode.toLowerCase());
    expect(third.success, isTrue);
  });

  test('5 أكواد خاطئة تقفل الاستعادة 15 دقيقة، وتنتهي بانتهاء القفل',
      () async {
    final notifier = container.read(authControllerProvider.notifier);

    for (var attempt = 0; attempt < 5; attempt++) {
      final result = await notifier.verifyRecoveryCode('WRONGCODE0000');
      expect(result.success, isFalse);
    }
    expect(await recovery.isRecoveryLocked(), isTrue);

    // حتى الكود الصحيح مرفوض أثناء القفل.
    final whileLocked = await notifier.verifyRecoveryCode(variableCode);
    expect(whileLocked.success, isFalse);
    expect(
      whileLocked.message,
      contains('مقفلة'),
    );
    expect(
      (await auditRows('محاولة استعادة كلمة مرور فاشلة')).length,
      5,
    );

    // انتهاء القفل: يعمل الكود الصحيح من جديد.
    await database.database.update(
      'security_codes',
      <String, Object?>{
        'locked_until':
            DateTime.now().subtract(const Duration(minutes: 1)).toIso8601String(),
      },
      where: 'kind = ?',
      whereArgs: const <Object?>['recovery_lockout'],
    );
    expect(await recovery.isRecoveryLocked(), isFalse);
    final afterExpiry = await notifier.verifyRecoveryCode(variableCode);
    expect(afterExpiry.success, isTrue);
  });

  test('تدوير الكود المتغيّر من الإعدادات يُلغي القديم فورًا', () async {
    final rotated = await recovery.rotateVariableCode();
    expect(rotated, isNot(variableCode));

    final notifier = container.read(authControllerProvider.notifier);
    expect(
      (await notifier.verifyRecoveryCode(variableCode)).success,
      isFalse,
    );
    final verified = await notifier.verifyRecoveryCode(rotated);
    expect(verified.success, isTrue);
    expect(verified.recoveryKind, RecoveryCodeKind.variable);
    expect((await auditRows('تدوير كود الاستعادة')).length, 1);
  });

  test('لا يُخزَّن أي كود كنص صريح — البصمات فقط', () async {
    final rows = await database.database.query(
      'security_codes',
      where: "kind IN ('variable_recovery', 'main_recovery')",
    );
    expect(rows.length, 2);
    for (final row in rows) {
      final hash = row['code_hash'] as String?;
      expect(hash, isNotNull);
      expect(hash, startsWith(r'$argon2id$v=19$m=19456,t=2,p=1$'));
      expect(hash, isNot(contains(variableCode)));
      expect(hash, isNot(contains(mainCode)));
    }
  });

  test('الكود المتغيّر المولَّد بالصيغة المتفق عليها', () {
    for (var index = 0; index < 20; index++) {
      final code = RecoveryService.generateVariableCode();
      expect(
        RegExp(r'^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$')
            .hasMatch(code),
        isTrue,
      );
      expect(code.contains('0'), isFalse);
      expect(code.contains('O'), isFalse);
      expect(code.contains('1'), isFalse);
      expect(code.contains('I'), isFalse);
      expect(code.contains('L'), isFalse);
    }
  });
}
