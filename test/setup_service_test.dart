import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/audit_repository.dart';
import 'package:playhub_manager/src/data/repositories/partition_repository.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/audit_service.dart';
import 'package:playhub_manager/src/data/services/diagnostics_service.dart';
import 'package:playhub_manager/src/data/services/password_service.dart';
import 'package:playhub_manager/src/data/services/recovery_service.dart';
import 'package:playhub_manager/src/data/services/setup_service.dart';

import 'helpers/test_fixtures.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  late TestFixtures fixture;
  late SetupService setup;
  late UserRepository users;
  late PartitionRepository partitions;
  late SettingsRepository settings;

  setUp(() async {
    fixture = await TestFixtures.create(partitions: 0);
    users = UserRepository(fixture.database);
    partitions = PartitionRepository(fixture.database);
    settings = SettingsRepository(fixture.database);
    setup = SetupService(
      appDatabase: fixture.database,
      users: users,
      partitions: partitions,
      settings: settings,
      passwordService: PasswordService(),
      recoveryService: RecoveryService(
        appDatabase: fixture.database,
        passwordService: PasswordService(),
        audit: AuditService(
          repository: AuditRepository(fixture.database),
          diagnostics: DiagnosticsService(),
        ),
        diagnostics: DiagnosticsService(),
      ),
    );
  });

  tearDown(() async {
    await fixture.close();
  });

  test('الإعداد الأول ينفّذ كل الخطوات: الباسورد والأجهزة والمالك والسعر',
      () async {
    final result = await setup.run(
      adminPassword: 'Admin-2026',
      partitionCount: 4,
      baseHourlyRate: 6000,
      ownerUsername: 'owner',
      ownerPassword: 'Owner-2026',
    );

    expect(result.success, isTrue);

    expect(await users.adminPasswordExists(), isTrue);
    final hash = await users.adminPasswordHash();
    expect(hash, isNotNull);
    expect(await PasswordService().verify('Admin-2026', hash!), isTrue);

    expect((await partitions.listAll()).length, 4);

    final owner = await users.findByUsername('owner');
    expect(owner, isNotNull);
    expect(owner!.role.name, 'owner');

    final pricing = await settings.loadPricing();
    expect(pricing.baseHourlyRate, 6000);
    // مالتي يبدأ من سعر الساعة الحالي في التثبيت الجديد (D3).
    expect(pricing.multiHourlyRate, 6000);

    expect(await settings.isSetupComplete(), isTrue);

    // كود الاستعادة المتغيّر يُخزَّن كبصمة فقط، ويُعرض نصه مرة واحدة.
    final variableCode = result.variableCode;
    expect(variableCode, isNotNull);
    expect(
      RegExp(r'^[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}-[A-Z0-9]{4}$')
          .hasMatch(variableCode!),
      isTrue,
    );
    final codeRows = await fixture.database.database.query(
      'security_codes',
      where: 'kind = ?',
      whereArgs: const <Object?>['variable_recovery'],
    );
    expect(codeRows.length, 1);
    final storedHash = codeRows.first['code_hash'] as String?;
    expect(storedHash, isNotNull);
    expect(storedHash, isNot(contains(variableCode)));
    // البصمة مخزّنة على الصيغة الموحّدة (بلا شرطات) — التحقق يوحّد أولًا.
    expect(
      await PasswordService().verify(
        RecoveryService.normalizeCode(variableCode),
        storedHash!,
      ),
      isTrue,
    );
  });

  test('فشل أي خطوة يُلغي كل الإعداد — ما فيش بيانات ناقصة', () async {
    // اسم مستخدم موجود مسبقًا يجعل إنشاء المالك يفشل داخل المعاملة.
    await users.createUser(
      username: 'owner',
      displayName: 'موجود',
      role: UserRole.cashier,
      passwordHash: 'hash-value',
    );

    await expectLater(
      setup.run(
        adminPassword: 'Admin-2026',
        partitionCount: 4,
        baseHourlyRate: 6000,
        ownerUsername: 'owner',
        ownerPassword: 'Owner-2026',
      ),
      throwsA(isA<Exception>()),
    );

    // باسورد الأدمن لم يُكتب، ولا وحدات أُنشئت.
    expect(await users.adminPasswordExists(), isFalse);
    expect((await partitions.listAll()).isEmpty, isTrue);
  });
}
