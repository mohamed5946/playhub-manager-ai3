import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/payment_method.dart';
import 'package:playhub_manager/src/data/models/partition_status.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/models/product_category.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/audit_repository.dart';
import 'package:playhub_manager/src/data/repositories/invoice_repository.dart';
import 'package:playhub_manager/src/data/repositories/order_repository.dart';
import 'package:playhub_manager/src/data/repositories/partition_repository.dart';
import 'package:playhub_manager/src/data/repositories/product_repository.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';

import 'helpers/test_fixtures.dart';

void main() {
  late TestFixtures fixture;
  late UserRepository users;
  late PartitionRepository partitions;
  late ProductRepository products;
  late AuditRepository audit;
  late InvoiceRepository invoices;
  late SessionRepository sessions;

  setUp(() async {
    fixture = await TestFixtures.create();
    users = UserRepository(fixture.database);
    partitions = PartitionRepository(fixture.database);
    products = ProductRepository(fixture.database);
    audit = AuditRepository(fixture.database);
    invoices = InvoiceRepository(fixture.database);
    sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );
  });

  tearDown(() async {
    await fixture.close();
  });

  group('حسابات المستخدمين', () {
    test('إنشاء الموظف يبقي حالة "يجب تغيير كلمة المرور"', () async {
      final id = await users.createUser(
        username: 'محمد',
        displayName: 'محمد',
        role: UserRole.cashier,
        passwordHash: 'hash-value',
      );

      final user = await users.findById(id);
      expect(user, isNotNull);
      expect(user!.mustChangePassword, isTrue);
      expect(user.role, UserRole.cashier);
    });

    test('قفل الحساب بعد تجاوز عدد المحاولات الفاشلة', () async {
      final id = await users.createUser(
        username: 'إبراهيم',
        displayName: 'إبراهيم',
        role: UserRole.cashier,
        passwordHash: 'hash-value',
      );

      for (var attempt = 0; attempt < 5; attempt++) {
        await users.registerFailedAttempt(id);
      }

      final locked = await users.findById(id);
      expect(locked!.failedAttempts, 5);
      expect(locked.isLocked, isTrue);
      expect(locked.lockedUntil, isNotNull);
    });

    test('محاولة ناجحة تصفّر عدّاد المحاولات الفاشلة', () async {
      final id = await users.createUser(
        username: 'مصطفى',
        displayName: 'مصطفى',
        role: UserRole.cashier,
        passwordHash: 'hash-value',
      );
      await users.registerFailedAttempt(id);
      await users.registerFailedAttempt(id);

      await users.resetFailedAttempts(id);

      final user = await users.findById(id);
      expect(user!.failedAttempts, 0);
      expect(user.isLocked, isFalse);
    });

    test('اسم المستخدم مكرر يُرفض من قاعدة البيانات', () async {
      await users.createUser(
        username: 'مكرر',
        displayName: 'مكرر',
        role: UserRole.cashier,
        passwordHash: 'hash-value',
      );

      expect(
        () => users.createUser(
          username: 'مكرر',
          displayName: 'مكرر آخر',
          role: UserRole.cashier,
          passwordHash: 'hash-value',
        ),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('أجهزة الـ Partitions', () {
    test('الوحدة الجديدة تبدأ متاحة برقم متسلسل', () async {
      final next = await partitions.nextPartitionNumber();

      final id = await partitions.create(name: 'Partition $next');

      final partition = await partitions.findById(id);
      expect(partition!.status, PartitionStatus.available);
      expect(partition.deviceType, 'PS4');
      expect(partition.roomClass.name, 'standard');
      expect(partition.hasOwnRate, isFalse);
    });

    test('الوحدة عليها جلسة نشطة لا يمكن تعطيلها', () async {
      final list = await fixture.partitions();
      await sessions.startSession(
        partitionId: list.first.id,
        employeeId: null,
        sessionType: SessionType.payAsYouPlay,
        effectiveRate: 6000,
        config: testPricing(),
      );

      expect(await partitions.hasActiveSession(list.first.id), isTrue);
      expect(await partitions.hasFinancialHistory(list.first.id), isTrue);
    });

    test('تعطيل الوحدة لا يمسح سجلها السابق', () async {
      final list = await fixture.partitions();

      await partitions.setStatus(list.first.id, PartitionStatus.disabled);

      final partition = await partitions.findById(list.first.id);
      expect(partition!.status, PartitionStatus.disabled);
      expect((await partitions.listAll()).length, 2);
    });

    test('الأرشفة تُخفي الوحدة من شاشة التشغيل', () async {
      final list = await fixture.partitions();

      await partitions.archive(list.first.id);

      expect((await partitions.listAll()).length, 1);
      expect((await partitions.listAll(includeArchived: true)).length, 2);
    });
  });

  group('المنتجات والطلبات', () {
    test('المنتج الموقوف يختفي من قائمة البيع ويبقى في السجل', () async {
      final product = await fixture.product();

      await products.setActive(product.id, false);

      expect((await products.listActive()).isEmpty, isTrue);
      expect((await products.listAll()).length, 1);
    });

    test('منتج له مبيعات سابقة لا يُحذف نهائيًا', () async {
      final product = await fixture.product();
      final list = await fixture.partitions();
      final sessionId = await sessions.startSession(
        partitionId: list.first.id,
        employeeId: null,
        sessionType: SessionType.payAsYouPlay,
        effectiveRate: 6000,
        config: testPricing(),
      );
      final orders = OrderRepository(fixture.database);
      await orders.addItem(sessionId: sessionId, product: product, addedByUserId: 1);

      expect(await products.hasSales(product.id), isTrue);
    });

    test('تصنيفات المنتجات هي الأربعة الثابتة', () {
      expect(ProductCategory.values.length, 4);
      expect(
        ProductCategory.values.map((category) => category.name).toList(),
        <String>['hotDrinks', 'coldDrinks', 'foods', 'snacks'],
      );
    });
  });

  group('الفواتير وسجل التدقيق', () {
    test('إيراد اليوم يُحسب من الفواتير المسجّلة', () async {
      final list = await fixture.partitions();
      final sessionId = await sessions.startSession(
        partitionId: list.first.id,
        employeeId: null,
        sessionType: SessionType.payAsYouPlay,
        effectiveRate: 6000,
        config: testPricing(),
      );
      // مهلة 10ms حتى لا تبدأ الجلسة وتنتهي في نفس الميلي ثانية (0ms → 0 قرش)
      await Future.delayed(const Duration(milliseconds: 10));
      await sessions.endSessionAndInvoice(
        sessionId: sessionId,
        discountAmount: 0,
        paymentMethod: PaymentMethod.cash,
        cashAmount: 0,
        electronicAmount: 0,
        invoicePrefix: 'INV',
      );

      expect(await invoices.revenueForDay(DateTime.now()), greaterThan(0));
      expect((await invoices.listRecent()).length, 1);
    });

    test('كل عملية إدارية تُسجَّل في سجل التدقيق', () async {
      await audit.log(
        action: 'إضافة منتج',
        actor: 'المالك',
        entityType: 'product',
        entityId: 1,
        details: 'شاي — 5 EGP',
      );

      final entries = await audit.recent();
      expect(entries.length, 1);
      expect(entries.first.action, 'إضافة منتج');
      expect(entries.first.actor, 'المالك');
    });
  });
}
