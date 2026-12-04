import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/models/partition.dart';
import 'package:playhub_manager/src/data/models/pricing_config.dart';
import 'package:playhub_manager/src/data/models/product.dart';
import 'package:playhub_manager/src/data/models/product_category.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/partition_repository.dart';
import 'package:playhub_manager/src/data/repositories/product_repository.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';

/// قاعدة بيانات في الذاكرة مع بيانات بداية جاهزة للاختبار.
/// كل المبالغ بالأقروش.
class TestFixtures {
  TestFixtures._(this.database);

  final AppDatabase database;

  /// معرّف موظف الاختبار المزروع في seed — أول مستخدم في القاعدة (id = 1).
  /// قيود FK على added_by_user_id و employee_id تحتاجه موجودًا.
  late final int testerId;

  static Future<TestFixtures> create({int partitions = 2}) async {
    final database = await AppDatabase.openInMemory();
    final fixture = TestFixtures._(database);
    await fixture.seed(partitions: partitions);
    return fixture;
  }

  Future<void> seed({int partitions = 2}) async {
    final partitionRepository = PartitionRepository(database);
    for (var index = 1; index <= partitions; index++) {
      await partitionRepository.create(
          name: 'Partition $index', deviceType: 'PS4');
    }

    final settingsRepository = SettingsRepository(database);
    final pricing = await settingsRepository.loadPricing();
    await settingsRepository.savePricing(
      pricing.copyWith(baseHourlyRate: 6000, minMinutes: 0, minAmount: 0),
    );

    final productRepository = ProductRepository(database);
    await productRepository.create(
      name: 'شاي',
      category: ProductCategory.hotDrinks,
      salePrice: 500,
    );

    // موظف اختبار واحد — كل الاختبارات التي تمرّر addedByUserId: 1
    // أو employeeId: 1 تعتمد على وجوده (FK إلى users).
    // إنشاء إن لم يوجد: إنشاء TestFixtures ثانٍ في نفس الملف يشارك نفس
    // قاعدة :memory: (singleInstance) فيفشل الإدخال المكرر بـ UNIQUE.
    final existing = await database.database.query(
      'users',
      columns: <String>['id'],
      where: 'username = ?',
      whereArgs: <Object?>['tester'],
      limit: 1,
    );
    testerId = existing.isNotEmpty
        ? existing.first['id'] as int
        : await UserRepository(database).createUser(
            username: 'tester',
            displayName: 'موظف الاختبار',
            role: UserRole.cashier,
            passwordHash: 'test-only-hash',
          );
  }

  Future<List<Partition>> partitions() =>
      PartitionRepository(database).listAll();

  Future<Partition> partition(int id) async =>
      (await PartitionRepository(database).findById(id))!;

  Future<Product> product() async {
    final products = await ProductRepository(database).listAll();
    return products.first;
  }

  Future<void> close() => database.close();
}

/// قواعد تسعير جاهزة للاختبار — السعر 60 جنيهًا في الساعة (6000 قرش).
PricingConfig testPricing({
  int baseHourlyRate = 6000,
  int multiHourlyRate = 6000,
  int minMinutes = 0,
  int minAmount = 0,
}) =>
    PricingConfig(
      baseHourlyRate: baseHourlyRate,
      multiHourlyRate: multiHourlyRate,
      roundingMode: PricingConfig.empty.roundingMode,
      minMinutes: minMinutes,
      minAmount: minAmount,
      vipMultiplier: 1.5,
      groupPlayMode: PricingConfig.empty.groupPlayMode,
      groupPlayAmount: 0,
      groupPlayPercent: 0,
      groupPlayHourlyRate: 0,
    );
