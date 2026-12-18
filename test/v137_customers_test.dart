import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/features/customers/customers_screen.dart';
import 'package:playhub_manager/features/customers/loyalty_screen.dart';
import 'package:playhub_manager/features/customers/packages_screen.dart';
import 'package:playhub_manager/providers.dart';
import 'package:playhub_manager/repos/customer_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';

/// v1.3.7 — العملاء/الولاء/الباقات:
/// بند 3) الضغط على صف العميل يفتح ملفه (بيانات + جلسات + نقاط/رصيد)
///        مع تعديل وحذف بتأكيد واضح (أرشفة لو له سجل، حذف نهائي لو لم يُستخدم).
/// بند 7) حدود مستويات الولاء: فضي 100 / ذهبي 500 / مميز 1,500.
/// بند 13) أسماء كاملة بلا قص بنقط — الاسم الطويل جدًا يلفّ ويظهر كاملًا.
/// بند 17) حالة فاضية بإرشاد وزر بدل أصفار/فراغ صامت.
/// كل البيانات هنا بيانات تيست في قاعدة مؤقتة — لا بيانات حقيقية.
const longName = 'عبد الرحمن محمد أحمد السيد إبراهيم الشاذلي النجار الحلواني صاحب محل البلايستيشن الكبير';

Future<void> pumpScreen(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1500, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserProvider.overrideWith((ref) => const AuthUser(1, 'admin', 'admin', false)),
      ],
      child: MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: screen)),
      ),
    ),
  );
  // مستقبلات قاعدة البيانات الحقيقية تكمل خارج fake-async.
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> settle(WidgetTester tester) async {
  // جولتين: الأولى تكمل عملية قاعدة البيانات وتطلق bump،
  // والثانية تكمل مستقبل القائمة الجديد الذي بدأ مع إعادة البناء.
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  group('بند 7 — حدود مستويات الولاء 100/500/1,500', () {
    setUp(() {
      Settings.setForTest('tier_silver', '100');
      Settings.setForTest('tier_gold', '500');
      Settings.setForTest('tier_vip', '1500');
    });

    test('الحد نفسه يدخل المستوى، ونقطة قبله لا', () {
      expect(CustomerRepo.tierOf(0).name, 'برونزي');
      expect(CustomerRepo.tierOf(99).name, 'برونزي');
      expect(CustomerRepo.tierOf(100).name, 'فضي');
      expect(CustomerRepo.tierOf(499).name, 'فضي');
      expect(CustomerRepo.tierOf(500).name, 'ذهبي');
      expect(CustomerRepo.tierOf(1499).name, 'ذهبي');
      expect(CustomerRepo.tierOf(1500).level, 3);
      expect(CustomerRepo.tierOf(5000).level, 3);
    });
  });

  group('قاعدة بيانات حقيقية مؤقتة', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ph137cust');
      await AppDb.open('${dir.path}/t.db');
      await Settings.load();
      Settings.setForTest('tier_silver', '100');
      Settings.setForTest('tier_gold', '500');
      Settings.setForTest('tier_vip', '1500');
    });

    tearDown(() async {
      await AppDb.close();
      await dir.delete(recursive: true);
    });

    test('بند 3 — حذف عميل لم يُستخدم: حذف نهائي + تدقيق', () async {
      final id = await CustomerRepo.create('TEST-DELETE-137', '01000000000');
      expect(await CustomerRepo.deleteOrArchive(id), 'deleted');
      expect(await CustomerRepo.byId(id), isNull);
      final audit = await AppDb.db.query('audit_log', where: 'entity = ?', whereArgs: ['customer:$id']);
      expect(audit.map((r) => r['action']), contains('حذف عميل نهائيًا'));
    });

    test('بند 3 — حذف عميل له سجل: أرشفة تخفيه وتبقي سجله + تدقيق', () async {
      final id = await CustomerRepo.create('عميل بسجل', null);
      await AppDb.db.update('customers', {'loyalty_points': 250, 'total_spent': 300},
          where: 'id = ?', whereArgs: [id]);
      await AppDb.db.insert('balance_tx', {
        'customer_id': id, 'amount': 50, 'kind': 'topup', 'note': 'شحن',
        'ts': DateTime.now().millisecondsSinceEpoch,
      });
      expect(await CustomerRepo.deleteOrArchive(id), 'archived');
      final row = await CustomerRepo.byId(id);
      expect(row, isNotNull, reason: 'السجل محفوظ للتقارير');
      expect(row!['archived'], 1);
      expect((await CustomerRepo.all()).map((r) => r['id']), isNot(contains(id)),
          reason: 'المؤرشف لا يظهر في القوائم');
      expect((await CustomerRepo.all(q: 'بسجل')), isEmpty, reason: 'ولا في البحث');
      final tx = await CustomerRepo.balanceTx(id);
      expect(tx.length, 1, reason: 'حركاته باقية');
      final audit = await AppDb.db.query('audit_log', where: 'entity = ?', whereArgs: ['customer:$id']);
      expect(audit.map((r) => r['action']), contains('أرشفة عميل'));
    });

    test('بند 3 — الحذف مرفوض مع رصيد موجب أو باقة نشطة أو جلسة مفتوحة', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final rich = await CustomerRepo.create('معاه رصيد', null);
      await AppDb.db.update('customers', {'balance': 75}, where: 'id = ?', whereArgs: [rich]);
      await expectLater(CustomerRepo.deleteOrArchive(rich), throwsException);
      expect((await CustomerRepo.byId(rich))!['archived'], 0);

      final pkgId = await CustomerRepo.createPackage(name: 'باقة تيست', kind: 'hours', price: 100, hours: 5);
      final withPkg = await CustomerRepo.create('معاه باقة', null);
      await AppDb.db.insert('customer_packages', {
        'customer_id': withPkg, 'package_id': pkgId, 'remaining_minutes': 120,
        'status': 'active', 'created_at': now,
      });
      await expectLater(CustomerRepo.deleteOrArchive(withPkg), throwsException);

      final pId = await AppDb.db
          .insert('partitions', {'name': 'Partition 1', 'device_type': 'PS5', 'created_at': now});
      final uId = await AppDb.db.insert('users', {
        'username': 'admin', 'password_hash': 'x', 'salt': 'x', 'role': 'admin', 'created_at': now,
      });
      final playing = await CustomerRepo.create('بيلعب دلوقتي', null);
      await AppDb.db.insert('sessions', {
        'partition_id': pId, 'type': 'open', 'customer_id': playing, 'user_id': uId,
        'start_ts': now, 'hourly_snapshot': 30, 'policy_snapshot': '{}', 'status': 'active',
      });
      await expectLater(CustomerRepo.deleteOrArchive(playing), throwsException);
    });

    test('بند 3 — تعديل العميل يحفظ ويُدقَّق، والاسم الطويل يرجع كاملًا', () async {
      final id = await CustomerRepo.create(longName, null);
      expect((await CustomerRepo.byId(id))!['name'], longName);
      await CustomerRepo.update(id, 'اسم بعد التعديل', '01111111111');
      final row = await CustomerRepo.byId(id);
      expect(row!['name'], 'اسم بعد التعديل');
      expect(row['phone'], '01111111111');
      final audit = await AppDb.db.query('audit_log', where: 'entity = ?', whereArgs: ['customer:$id']);
      expect(audit.map((r) => r['action']), contains('تعديل عميل'));
    });

    testWidgets('بند 3+13 — الضغط على صف العميل يفتح ملفه، والاسم الطويل كامل بلا قص',
        (tester) async {
      late int id;
      await tester.runAsync(() async {
        id = await CustomerRepo.create(longName, '01012345678');
        await AppDb.db.update('customers', {'loyalty_points': 620, 'balance': 40},
            where: 'id = ?', whereArgs: [id]);
      });
      await pumpScreen(tester, const CustomersScreen());
      expect(find.text(longName), findsOneWidget, reason: 'الاسم كامل في الصف');
      expect(tester.takeException(), isNull, reason: 'لا overflow مع الاسم الطويل');

      await tester.ensureVisible(find.text(longName));
      await tester.tap(find.text(longName));
      await settle(tester);

      // الملف مفتوح: الاسم (عنوان) + النقاط/المستوى + الرصيد + أزرار تعديل/حذف.
      expect(find.text(longName), findsWidgets);
      expect(find.textContaining('نقاط الولاء'), findsOneWidget);
      expect(find.text('620'), findsWidgets);
      expect(find.textContaining('ذهبي'), findsWidgets);
      expect(find.text('آخر الجلسات'), findsOneWidget);
      expect(find.text('تعديل'), findsOneWidget);
      expect(find.text('حذف'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('بند 3 — تعديل من ملف العميل يحفظ الاسم الجديد', (tester) async {
      await tester.runAsync(() => CustomerRepo.create('قبل التعديل', null));
      await pumpScreen(tester, const CustomersScreen());
      await tester.tap(find.text('قبل التعديل'));
      await settle(tester);
      await tester.tap(find.text('تعديل'));
      await settle(tester);
      await tester.enterText(find.byType(TextField).at(1), 'بعد التعديل');
      await tester.tap(find.text('حفظ'));
      await settle(tester);
      expect(find.text('بعد التعديل'), findsOneWidget);
      expect(find.text('قبل التعديل'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('بند 3 — حذف بتأكيد واضح يزيل العميل من القائمة وقاعدة البيانات',
        (tester) async {
      late int id;
      await tester.runAsync(() async {
        id = await CustomerRepo.create('TEST-DELETE-137', null);
      });
      await pumpScreen(tester, const CustomersScreen());
      await tester.tap(find.text('TEST-DELETE-137'));
      await settle(tester);
      await tester.tap(find.text('حذف'));
      await settle(tester);
      // التأكيد يشرح ما سيحدث قبل التنفيذ.
      expect(find.textContaining('سيختفي العميل من كل القوائم'), findsOneWidget);
      expect(find.textContaining('سيُؤرشَف'), findsOneWidget);
      await tester.tap(find.text('حذف العميل'));
      await settle(tester);
      await tester.pump(const Duration(seconds: 3)); // toast يخلص
      await tester.runAsync(() async {
        expect(await CustomerRepo.byId(id), isNull, reason: 'اتحذف من قاعدة البيانات');
      });
      expect(find.text('TEST-DELETE-137'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('بند 17 — العملاء فاضية: إرشاد وزر بدل فراغ', (tester) async {
      await pumpScreen(tester, const CustomersScreen());
      expect(find.text('لا يوجد عملاء بعد'), findsOneWidget);
      expect(find.textContaining('أضف أول عميل'), findsOneWidget);
      expect(find.text('عميل جديد'), findsWidgets, reason: 'زر في الهيدر وزر في الحالة الفاضية');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('بند 7+17 — الولاء: حدود 100/500/1,500 مكتوبة، وحالات فاضية بإرشاد وزر',
        (tester) async {
      await pumpScreen(tester, const LoyaltyScreen());
      expect(find.text('من 100 نقطة'), findsOneWidget);
      expect(find.text('من 500 نقطة'), findsOneWidget);
      expect(find.text('من 1,500 نقطة'), findsOneWidget);
      expect(find.text('من 100 إلى 499 نقطة'), findsOneWidget);
      expect(find.text('من 500 إلى 1,499 نقطة'), findsOneWidget);
      expect(find.text('من 1,500 نقطة فأكثر'), findsOneWidget);
      expect(find.text('لا توجد مكافآت بعد'), findsOneWidget);
      expect(find.text('مكافأة جديدة'), findsWidgets);
      expect(find.text('لا يوجد عملاء بعد'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('بند 13+17 — الباقات: فاضية بإرشاد وزر، وأسماء طويلة كاملة في الجدول والبطاقة',
        (tester) async {
      await pumpScreen(tester, const PackagesScreen());
      expect(find.text('لا توجد باقات بعد'), findsOneWidget);
      expect(find.text('باقة جديدة'), findsWidgets);
      expect(find.text('لم تُبع أي باقة بعد'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'لا overflow في الحالة الفاضية');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();

      const longPkg = 'باقة العشر ساعات الذهبية الخاصة بعطلة نهاية الأسبوع مع رصيد إضافي للمشروبات';
      late int cid, pid;
      await tester.runAsync(() async {
        cid = await CustomerRepo.create(longName, null);
        pid = await CustomerRepo.createPackage(
            name: longPkg, kind: 'hours', price: 200, hours: 10);
      });
      await pumpScreen(tester, const PackagesScreen());
      expect(tester.takeException(), isNull, reason: 'لا overflow في بطاقة باقة باسم طويل');
      await tester.runAsync(() => AppDb.db.insert('customer_packages', {
            'customer_id': cid, 'package_id': pid, 'remaining_minutes': 300,
            'status': 'active', 'created_at': DateTime.now().millisecondsSinceEpoch,
          }));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await pumpScreen(tester, const PackagesScreen());
      expect(find.text(longPkg), findsWidgets, reason: 'اسم الباقة كامل في البطاقة والجدول');
      expect(find.text(longName), findsOneWidget, reason: 'اسم العميل كامل في جدول باقات العملاء');
      expect(tester.takeException(), isNull, reason: 'لا overflow مع الأسماء الطويلة');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
