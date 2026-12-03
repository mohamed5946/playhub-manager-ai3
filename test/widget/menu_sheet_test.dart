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

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('المنيو مقسّم بالتصنيفات ويضيف الصنف إلى فاتورة الجلسة',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final signedIn = await _seedSignedInUser(database);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await database.close();
    });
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

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
          // قيمة جاهزة فورًا: build() المزيّف غير المتزامن لم يكن
          // ليكتمل قبل قراءة _add لـ valueOrNull فيعود الفاعل null.
          authControllerProvider.overrideWithValue(
            AsyncValue<AuthState>.data(AuthState(user: signedIn)),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: MenuSheet(sessionId: sessionId)),
        ),
      ),
    );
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

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('انتهاء المدة الثابتة يعرض شريحة التنبيه ويمنع إضافة الأصناف',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final signedIn = await _seedSignedInUser(database);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await database.close();
    });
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

    // نرجع بداية الجلسة ساعتين إلى الوراء فتصير المدة المحددة قد انتهت.
    final past = DateTime.now().subtract(const Duration(hours: 2));
    await database.database.update(
      'sessions',
      <String, Object?>{'started_at': past.toIso8601String()},
      where: 'id = ?',
      whereArgs: <Object?>[sessionId],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
          // قيمة جاهزة فورًا: build() المزيّف غير المتزامن لم يكن
          // ليكتمل قبل قراءة _add لـ valueOrNull فيعود الفاعل null.
          authControllerProvider.overrideWithValue(
            AsyncValue<AuthState>.data(AuthState(user: signedIn)),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(body: MenuSheet(sessionId: sessionId)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 400)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('انتهت المدة'), findsOneWidget);

    // الضغط على الصنف بعد انتهاء الوقت لا يضيفه إلى الطلب.
    // first: بطاقة الصنف نفسها؛ مضخّات الوقت الحقيقي في هذا الاختبار
    // تجعل الباحث يطابق نص البطاقة مرتين لنفس البلاطة.
    await tester.tap(find.text('شاي').first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final items = await OrderRepository(database).listForSession(sessionId);
    expect(items, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}
