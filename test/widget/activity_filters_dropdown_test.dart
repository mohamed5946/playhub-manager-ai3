import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/features/auth/auth_state.dart';
import 'package:playhub_manager/src/features/records/records_screen.dart';
import 'package:playhub_manager/src/providers.dart';

class _SignedInAuthController extends AuthController {
  _SignedInAuthController(this.signedInUser);

  final User signedInUser;

  @override
  Future<AuthState> build() async => AuthState(user: signedInUser);
}

Future<void> _seedAudit(
  AppDatabase database, {
  required int actorId,
  required String actor,
  required String action,
  required DateTime at,
}) async {
  await database.database.insert('audit_log', <String, Object?>{
    'action': action,
    'actor': actor,
    'actor_user_id': actorId,
    'details': action,
    'created_at': at.toIso8601String(),
  });
}

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('فلاتر السجلات قوائم منسدلة تفلتر النشاط', (tester) async {
    final database = await AppDatabase.openInMemory();
    final users = UserRepository(database);
    final ownerId = await users.createUser(
      username: 'admin',
      displayName: 'المالك',
      role: UserRole.owner,
      passwordHash: 'hash',
      mustChangePassword: false,
    );
    final mostafaId = await users.createUser(
      username: 'mostafa',
      displayName: 'Mostafa',
      role: UserRole.cashier,
      passwordHash: 'hash',
      mustChangePassword: false,
    );
    final formerId = await users.createUser(
      username: 'oldcashier',
      displayName: 'كاشير سابق',
      role: UserRole.cashier,
      passwordHash: 'hash',
      mustChangePassword: false,
    );
    await users.updateUser(formerId, isActive: false);
    final owner = (await users.findById(ownerId))!;

    final now = DateTime.now();
    // منتصف اليوم حتى الآن — دائمًا داخل اليوم الحالي وقبل الآن، مهما
    // كانت ساعة التشغيل (بذرة نسبية لـ now فقط تنكسر بعد منتصف الليل).
    final startOfToday = DateTime(now.year, now.month, now.day);
    final midToday = startOfToday.add(
      Duration(minutes: now.difference(startOfToday).inMinutes ~/ 2),
    );
    final yesterday = startOfToday.subtract(const Duration(hours: 2));
    await _seedAudit(database,
        actorId: mostafaId, actor: 'mostafa', action: 'دخول', at: midToday);
    await _seedAudit(database,
        actorId: mostafaId,
        actor: 'mostafa',
        action: 'إصدار فاتورة',
        at: midToday.subtract(const Duration(minutes: 1)));
    await _seedAudit(database,
        actorId: ownerId,
        actor: 'admin',
        action: 'دخول',
        at: midToday.subtract(const Duration(minutes: 2)));
    await _seedAudit(database,
        actorId: mostafaId,
        actor: 'mostafa',
        action: 'دخول',
        at: yesterday);

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
        authControllerProvider
            .overrideWith(() => _SignedInAuthController(owner)),
      ],
    );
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
    await container.read(authControllerProvider.future);
    await tester.pumpAndSettle();

    // وضع المطور مغلق افتراضيًا: لا تبويبات تشخيصي/تدقيق.
    expect(find.text('السجل التشخيصي'), findsNothing);
    expect(find.text('سجل التدقيق'), findsNothing);

    // القوائم الثلاث موجودة كأزرار منسدلة لا شرائح.
    expect(find.text('الموظف'), findsOneWidget);
    expect(find.text('الفترة'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(SegmentedButton), findsNothing);

    // الافتراضي يوم: 3 إجراءات اليوم.
    expect(find.text('3 إجراء في الفترة'), findsOneWidget);
    expect(find.text('إصدار فاتورة'), findsOneWidget);

    // فلتر الموظف: القائمة تحوي الكل والنشطين وقسم السابقين.
    await tester.tap(find.text('الموظف'));
    await tester.pumpAndSettle();
    // زر القائمة نفسه يعرض «الكل» أيضًا، فالقائمة تحوي نسخة ثانية.
    expect(find.text('الكل'), findsWidgets);
    expect(find.text('Mostafa'), findsWidgets);
    expect(find.text('موظفون سابقون'), findsOneWidget);
    expect(find.text('كاشير سابق'), findsOneWidget);
    await tester.tap(find.text('Mostafa').last);
    await tester.pumpAndSettle();
    expect(find.text('2 إجراء في الفترة'), findsOneWidget);
    expect(find.text('إصدار فاتورة'), findsOneWidget);

    // فلتر الفترة أسبوع: كل إجراءات الأسبوع للموظف المختار.
    await tester.tap(find.text('الفترة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أسبوع').last);
    await tester.pumpAndSettle();
    expect(find.text('3 إجراء في الفترة'), findsOneWidget);

    // اليوم: قائمة اليوم تظهر باختياراتها السريعة داخلها.
    await tester.tap(find.text('الفترة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('يوم').last);
    await tester.pumpAndSettle();
    expect(find.text('اليوم'), findsOneWidget);
    await tester.tap(find.text('النهاردة'));
    await tester.pumpAndSettle();
    expect(find.text('امبارح'), findsOneWidget);
    expect(find.text('أول امبارح'), findsOneWidget);
    expect(find.text('اختر يوم'), findsOneWidget);
    await tester.tap(find.text('امبارح').last);
    await tester.pumpAndSettle();
    expect(find.text('1 إجراء في الفترة'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}
