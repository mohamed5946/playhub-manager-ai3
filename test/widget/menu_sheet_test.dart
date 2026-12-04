import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/pricing_config.dart';
import 'package:playhub_manager/src/data/models/product_category.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/models/user.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/features/auth/auth_state.dart';
import 'package:playhub_manager/src/data/repositories/order_repository.dart';
import 'package:playhub_manager/src/data/repositories/partition_repository.dart';
import 'package:playhub_manager/src/data/repositories/product_repository.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/menu/menu_sheet.dart';
import 'package:playhub_manager/src/providers.dart';

/// مستخدم مسجّل دخوله لاختبارات الشيت — الإضافة تطلب معرّف فاعل حقيقي
/// (FK إلى users)، والتحكم الحقيقي بلا مستخدم في بيئة الاختبار.
Future<User> _seedSignedInUser(AppDatabase database) async {
  // إنشاء إن لم يوجد: الاختبار السابق قد يترك قاعدته مفتوحة عند فشله
  // فيشارك هذا الاختبار نفس قاعدة :memory: (singleInstance).
  final existing = await database.database.query(
    'users',
    columns: <String>['id'],
    where: 'username = ?',
    whereArgs: <Object?>['tester'],
    limit: 1,
  );
  final id = existing.isNotEmpty
      ? existing.first['id'] as int
      : await UserRepository(database).createUser(
          username: 'tester',
          displayName: 'موظف الاختبار',
          role: UserRole.cashier,
          passwordHash: 'test-only-hash',
        );
  return (await UserRepository(database).findById(id))!;
}

/// تحكم مصادقة مزيّف يعيد مستخدمًا مسجّلًا دخوله فورًا.
class _SignedInAuthController extends AuthController {
  _SignedInAuthController(this.signedInUser);

  final User signedInUser;

  @override
  Future<AuthState> build() async => AuthState(user: signedInUser);
}

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('المنيو مقسّم بالتصنيفات ويضيف الصنف إلى فاتورة الجلسة',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final signedIn = await _seedSignedInUser(database);
    final products = ProductRepository(database);
    await products.create(
      name: 'شاي',
      category: ProductCategory.hotDrinks,
      salePrice: 500,
    );
    await products.create(
      name: 'بيبسي',
      category: ProductCategory.coldDrinks,
      salePrice: 700,
    );

    final partitions = PartitionRepository(database);
    final partitionId = await partitions.create(name: 'Partition 1');
    final sessions = SessionRepository(
      appDatabase: database,
      pricing: const PricingService(),
    );
    final sessionId = await sessions.startSession(
      partitionId: partitionId,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: PricingConfig.empty,
    );

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
        authControllerProvider
            .overrideWith(() => _SignedInAuthController(signedIn)),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: MenuSheet(sessionId: sessionId)),
        ),
      ),
    );
    // انتظر اكتمال build() المزيّف قبل أي ضغطة — وإلا قرأ _add
    // valueOrNull قبل اكتماله فيعود الفاعل null ولا تُضاف الأصناف.
    await container.read(authControllerProvider.future);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('مشروبات ساخنة'), findsOneWidget);
    expect(find.text('مشروبات ساقعة'), findsOneWidget);
    expect(find.text('شاي'), findsOneWidget);
    expect(find.text('بيبسي'), findsOneWidget);

    await tester.tap(find.text('شاي'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('1 × شاي'), findsOneWidget);
    expect(find.textContaining('5.00'), findsWidgets);

    // تنظيف داخل جسم الاختبار: مؤقت الجلسات الحيّة (كل ثانية) يجب أن
    // يُلغى قبل رجوع الدالة، وإلا رفض _verifyInvariants الاختبار.
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await database.close();

  });

  testWidgets('تجاوز المدة الثابتة لا يمنع إضافة الأصناف ولا يعرض شريحة انتهاء',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final signedIn = await _seedSignedInUser(database);
    final products = ProductRepository(database);
    await products.create(
      name: 'شاي',
      category: ProductCategory.hotDrinks,
      salePrice: 500,
    );

    final partitions = PartitionRepository(database);
    final partitionId = await partitions.create(name: 'Partition 1');
    final sessions = SessionRepository(
      appDatabase: database,
      pricing: const PricingService(),
    );
    final sessionId = await sessions.startSession(
      partitionId: partitionId,
      employeeId: null,
      sessionType: SessionType.fixed,
      effectiveRate: 6000,
      config: PricingConfig.empty,
      fixedMinutes: 60,
      fixedAmount: 4000,
    );

    // نرجع بداية الجلسة ساعتين إلى الوراء فتصير الجلسة في وقت إضافي —
    // المنيو يبقى مفتوحًا، بلا شريحة انتهاء وبلا منع.
    final past = DateTime.now().subtract(const Duration(hours: 2));
    await database.database.update(
      'sessions',
      <String, Object?>{'started_at': past.toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[sessionId],
    );

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
        authControllerProvider
            .overrideWith(() => _SignedInAuthController(signedIn)),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: MenuSheet(sessionId: sessionId)),
        ),
      ),
    );
    // انتظر اكتمال build() المزيّف قبل أي ضغطة — وإلا قرأ _add
    // valueOrNull قبل اكتماله فيعود الفاعل null ولا تُضاف الأصناف.
    await container.read(authControllerProvider.future);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('انتهت المدة'), findsNothing);

    // الضغط على الصنف بعد تجاوز الوقت يضيفه إلى الطلب كالمعتاد.
    // first: بطاقة الصنف نفسها؛ مضخّات الوقت الحقيقي في هذا الاختبار
    // تجعل الباحث يطابق نص البطاقة مرتين لنفس البلاطة.
    await tester.tap(find.text('شاي').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final items = await OrderRepository(database).listForSession(sessionId);
    expect(items, isNotEmpty);
    expect(items.first.productName, 'شاي');

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await database.close();

  });
}
