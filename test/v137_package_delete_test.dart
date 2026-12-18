import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/repos/customer_repo.dart';

/// v1.3.7 — حذف الباقة: بلا اشتراكات حذف نهائي، اشتراكات نشطة رفض
/// واضح بعددها، اشتراكات منتهية فقط إيقاف عن البيع (active=0) حفاظًا
/// على سجل العملاء (المفتاح الخارجي يمنع الحذف النهائي مع أي اشتراك).
/// كل البيانات هنا بيانات تيست في قاعدة مؤقتة — لا بيانات حقيقية.
void main() {
  group('حذف الباقة — قاعدة بيانات حقيقية مؤقتة', () {
    late Directory dir;
    late int customerId;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ph137pkgdel');
      await AppDb.open('${dir.path}/t.db');
      await Settings.load();
      customerId = await CustomerRepo.create('عميل تيست حذف باقة', null);
    });

    tearDown(() async {
      await AppDb.close();
      await dir.delete(recursive: true);
    });

    Future<void> subscribe(int packageId,
        {int minutes = 0,
        double credit = 0,
        String status = 'active',
        int? expiresAt}) {
      return AppDb.db.insert('customer_packages', {
        'customer_id': customerId,
        'package_id': packageId,
        'remaining_minutes': minutes,
        'remaining_credit': credit,
        'expires_at': expiresAt,
        'status': status,
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    }

    Future<Map<String, Object?>?> packageRow(int id) async {
      final r =
          await AppDb.db.query('packages', where: 'id = ?', whereArgs: [id]);
      return r.isEmpty ? null : r.first;
    }

    Future<List<Object?>> auditActions(int id) async {
      final r = await AppDb.db.query('audit_log',
          where: 'entity = ?', whereArgs: ['package:$id'], orderBy: 'id');
      return r.map((e) => e['action']).toList();
    }

    test('بلا أي اشتراكات: حذف نهائي + تدقيق', () async {
      final id = await CustomerRepo.createPackage(
          name: 'باقة اتعملت بالغلط', kind: 'hours', price: 100, hours: 5);
      final r = await CustomerRepo.deletePackage(id);
      expect(r.outcome, PackageDeleteOutcome.deleted);
      expect(r.activeCount, 0);
      expect(await packageRow(id), isNull,
          reason: 'اتحذفت من قاعدة البيانات نهائيًا');
      expect(await auditActions(id), contains('حذف باقة نهائيًا'));
    });

    test('اشتراكات نشطة: رفض واضح بعددها ولا يتغيّر شيء', () async {
      final id = await CustomerRepo.createPackage(
          name: 'باقة عليها ناس', kind: 'hours', price: 100, hours: 5);
      await subscribe(id, minutes: 120); // نشط بمتبقي دقائق
      await subscribe(id, credit: 40); // نشط بمتبقي رصيد
      await subscribe(id, minutes: 0, status: 'consumed'); // منتهٍ لا يُحسب
      final r = await CustomerRepo.deletePackage(id);
      expect(r.outcome, PackageDeleteOutcome.blocked);
      expect(r.activeCount, 2);
      expect(r.message, contains('2'),
          reason: 'الرسالة توضح عدد الاشتراكات النشطة');
      final row = await packageRow(id);
      expect(row, isNotNull);
      expect(row!['active'], 1, reason: 'الرفض لا يوقف الباقة ولا يحذفها');
      final subs = await AppDb.db
          .query('customer_packages', where: 'package_id = ?', whereArgs: [id]);
      expect(subs.length, 3, reason: 'اشتراكات العملاء لم تُمس');
      expect(await auditActions(id),
          contains('محاولة حذف باقة مرفوضة لاشتراكات نشطة'));
    });

    test('اشتراكات منتهية فقط: إيقاف عن البيع وبقاء سجل العملاء', () async {
      final id = await CustomerRepo.createPackage(
          name: 'باقة قديمة', kind: 'hours', price: 100, hours: 5);
      final past = DateTime.now()
          .subtract(const Duration(days: 1))
          .millisecondsSinceEpoch;
      await subscribe(id, minutes: 0, status: 'consumed'); // مستهلك
      await subscribe(id,
          minutes: 60, expiresAt: past); // نشط شكليًا لكن منتهي الصلاحية
      final r = await CustomerRepo.deletePackage(id);
      expect(r.outcome, PackageDeleteOutcome.archived);
      expect(r.activeCount, 0);
      final row = await packageRow(id);
      expect(row, isNotNull,
          reason: 'تبقى حفاظًا على سجل العملاء (المفتاح الخارجي)');
      expect(row!['active'], 0, reason: 'موقوفة عن البيع');
      expect(
          (await CustomerRepo.packages(onlyActive: true)).map((p) => p['id']),
          isNot(contains(id)),
          reason: 'لا تظهر في الباقات القابلة للبيع');
      final subs = await AppDb.db
          .query('customer_packages', where: 'package_id = ?', whereArgs: [id]);
      expect(subs.length, 2, reason: 'سجل اشتراكات العملاء محفوظ كما هو');
      expect(await auditActions(id),
          contains('أرشفة باقة لها اشتراكات منتهية'));
    });
  });
}
