import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/diagnostics_entry.dart';
import 'package:playhub_manager/src/data/models/user.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/audit_repository.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/audit_service.dart';
import 'package:playhub_manager/src/data/services/diagnostics_service.dart';
import 'package:playhub_manager/src/data/services/password_service.dart';
import 'package:playhub_manager/src/data/services/recovery_service.dart';
import 'package:playhub_manager/src/features/about/about_screen.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/features/auth/auth_state.dart';
import 'package:playhub_manager/src/features/devtools/dev_tools_screen.dart';
import 'package:playhub_manager/src/features/navigation/nav_destinations.dart';
import 'package:playhub_manager/src/providers.dart';

/// بوابة أدوات المطور (بند 8): كود الدعوة، القفل، والشاشة.
void main() {
  SqliteInitializer.initialize(useIsolate: false);

  const testInviteCode = 'TestInvite-1234';

  late AppDatabase database;
  late RecoveryService recovery;
  late String inviteHash;

  Future<void> seed() async {
    database = await AppDatabase.openInMemory();
    inviteHash = await PasswordService().hash(testInviteCode);
    recovery = RecoveryService(
      appDatabase: database,
      passwordService: PasswordService(),
      audit: AuditService(
        repository: AuditRepository(database),
        diagnostics: DiagnosticsService(),
      ),
      diagnostics: DiagnosticsService(),
      inviteCodeHash: inviteHash,
    );
  }

  setUp(seed);

  tearDown(() async {
    await database.close();
  });

  test('الكود المطابق للبصمة يفتح البوابة، والخاطئ يفشل ويُسجَّل', () async {
    expect(await recovery.verifyDevInvite(testInviteCode), isTrue);
    expect(await recovery.verifyDevInvite('wrong-code'), isFalse);

    final failures = await database.database.query(
      'audit_log',
      where: 'action = ?',
      whereArgs: const <Object?>['محاولة فتح أدوات المطور فاشلة'],
    );
    expect(failures.length, 1);
    final opened = await database.database.query(
      'audit_log',
      where: 'action = ?',
      whereArgs: const <Object?>['فتح أدوات المطور'],
    );
    expect(opened.length, 1);
  });

  test('5 محاولات خاطئة تقفل البوابة 15 دقيقة', () async {
    for (var attempt = 0; attempt < 5; attempt++) {
      expect(await recovery.verifyDevInvite('wrong-code'), isFalse);
    }
    expect(await recovery.isDevInviteLocked(), isTrue);
    // الكود الصحيح مرفوض أثناء القفل.
    expect(await recovery.verifyDevInvite(testInviteCode), isFalse);

    await database.database.update(
      'security_codes',
      <String, Object?>{
        'locked_until':
            DateTime.now().subtract(const Duration(minutes: 1)).toIso8601String(),
      },
      where: 'kind = ?',
      whereArgs: const <Object?>['dev_invite'],
    );
    expect(await recovery.isDevInviteLocked(), isFalse);
    expect(await recovery.verifyDevInvite(testInviteCode), isTrue);
  });

  test('بصمة الدعوة لا تُخزَّن في قاعدة البيانات', () async {
    await recovery.verifyDevInvite('wrong-code');
    final rows = await database.database.query('security_codes');
    for (final row in rows) {
      expect(row['code_hash'], isNull);
    }
  });

  test('أدوات المطور قبل وجهة العملاء الأخيرة، وليست للمالك فقط', () {
    final devtools =
        navDestinations.firstWhere((item) => item.id == 'devtools');
    expect(navDestinations.last.id, 'customers');
    expect(navDestinations.indexOf(devtools), 10);
    expect(devtools.ownerOnly, isFalse);
    // حول البرنامج ما زال مفتوحًا لكل الموظفين بلا كود.
    final about = navDestinations.firstWhere((item) => item.id == 'about');
    expect(about.ownerOnly, isFalse);
    expect(navDestinations.indexOf(about), 9);
  });

  testWidgets('صفحة حول البرنامج تُفتح بلا أي كود', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: AboutScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PlayHub Manager'), findsOneWidget);
    expect(find.text('أدوات المطور'), findsNothing);
  });

  testWidgets('شاشة أدوات المطور تعرض التشخيص بعد فتح البوابة',
      (tester) async {
    final owner = User(
      id: 1,
      username: 'owner',
      displayName: 'owner',
      role: UserRole.owner,
      passwordHash: 'hash',
      mustChangePassword: false,
      isActive: true,
      failedAttempts: 0,
      createdAt: DateTime.now(),
    );
    await UserRepository(database).createUser(
      username: 'owner',
      displayName: 'owner',
      role: UserRole.owner,
      passwordHash: 'hash',
      mustChangePassword: false,
    );
    final diagnostics = DiagnosticsService();
    await diagnostics.log(
      level: DiagnosticsLevel.warning,
      category: 'test',
      message: 'ملاحظة تشخيصية للاختبار',
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
        diagnosticsServiceProvider.overrideWithValue(diagnostics),
        authControllerProvider.overrideWith(
          () => _UnlockedAuthController(owner),
        ),
      ],
    );
    await container.read(authControllerProvider.future);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: DevToolsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('أدوات المطور'), findsOneWidget);
    expect(find.text('تشخيص البرنامج'), findsOneWidget);
    expect(find.textContaining('1.0.6'), findsOneWidget);
    expect(find.text('أدوات المطور مقفلة'), findsNothing);

    // السجل التشخيصي تحت الطي — القائمة كسولة فلا يُبنى قبل التمرير.
    await tester.drag(
      find.byType(Scrollable).first,
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    expect(find.text('السجل التشخيصي'), findsOneWidget);
    await tester.drag(
      find.byType(Scrollable).first,
      const Offset(0, -800),
    );
    await tester.pumpAndSettle();
    expect(find.text('ملاحظة تشخيصية للاختبار'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('شاشة أدوات المطور مقفلة قبل إدخال الكود', (tester) async {
    final owner = User(
      id: 1,
      username: 'owner',
      displayName: 'owner',
      role: UserRole.owner,
      passwordHash: 'hash',
      mustChangePassword: false,
      isActive: true,
      failedAttempts: 0,
      createdAt: DateTime.now(),
    );
    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
        authControllerProvider.overrideWith(
          () => _LockedAuthController(owner),
        ),
      ],
    );
    await container.read(authControllerProvider.future);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: DevToolsScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('أدوات المطور مقفلة'), findsOneWidget);
    expect(find.text('تشخيص البرنامج'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
}

class _UnlockedAuthController extends AuthController {
  _UnlockedAuthController(this.signedInUser);

  final User signedInUser;

  @override
  Future<AuthState> build() async =>
      AuthState(user: signedInUser, devToolsUnlocked: true);
}

class _LockedAuthController extends AuthController {
  _LockedAuthController(this.signedInUser);

  final User signedInUser;

  @override
  Future<AuthState> build() async => AuthState(user: signedInUser);
}
