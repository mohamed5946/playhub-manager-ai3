import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/repos/session_repo.dart';
import 'package:playhub_manager/repos/shift_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/pricing.dart';

/// v1.3.3 — إنهاء جلسة Fixed بتجاوز + اختيار تحصيل/إعفاء الوقت الإضافي
/// + المقدَّم والباقي عند الدفع النقدي، ضد قاعدة بيانات حقيقية (مؤقتة).
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph133');
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  /// جلسة Fixed مخططة 60 دقيقة بسعر 30 ج.م/ساعة، بدأت قبل
  /// (planned + overrun) دقيقة، مع عميل ووردية مفتوحة.
  /// withItem: بند «مياه» بـ 12 ج.م ليصبح الإجمالي 50 مع الوقت الإضافي.
  Future<Map<String, Object?>> seed({int overrun = 15, bool withItem = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final adminId = await AuthService.createUser('admin', '1234', 'admin', mustChange: false);
    await ShiftRepo.open(adminId, 0);
    final shift = await ShiftRepo.openShiftFor(adminId);
    final pId = await AppDb.db.insert(
        'partitions', {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': now});
    final custId = await AppDb.db
        .insert('customers', {'name': 'عميل اختبار', 'created_at': now});
    final sId = await AppDb.db.insert('sessions', {
      'partition_id': pId,
      'type': 'fixed',
      'customer_id': custId,
      'user_id': adminId,
      'shift_id': shift!['id'],
      'players': 1,
      'start_ts': now - (60 + overrun) * 60 * 1000,
      'planned_minutes': 60,
      'hourly_snapshot': 30,
      'policy_snapshot': const PricingPolicy().encode(),
      'status': 'active',
    });
    if (withItem) {
      await AppDb.db.insert(
          'session_items', {'session_id': sId, 'name': 'مياه', 'price': 12, 'qty': 1, 'ts': now});
    }
    return {'adminId': adminId, 'customerId': custId, 'sessionId': sId};
  }

  Future<Map<String, Object?>> sessionRow(int id) async =>
      (await AppDb.db.query('sessions', where: 'id = ?', whereArgs: [id])).first;

  Future<Map<String, Object?>> invoiceRow(int id) async =>
      (await AppDb.db.query('invoices', where: 'id = ?', whereArgs: [id])).first;

  group('end() — الوقت الإضافي في بلوكات 15 دقيقة', () {
    test('تجاوز 15 دقيقة: أساسي 30 + بلوك 8 = 38', () async {
      final seedData = await seed(overrun: 15);
      await SessionRepo.end(seedData['sessionId'] as int);
      final s = await sessionRow(seedData['sessionId'] as int);
      expect(s['play_amount'], 38);
      expect(s['overtime_minutes'], 15);
      expect(s['overtime_amount'], 8);
      expect(s['billed_minutes'], 75);
    });

    test('بدون تجاوز: الأساسي فقط، بلا وقت إضافي', () async {
      final seedData = await seed(overrun: 0);
      await SessionRepo.end(seedData['sessionId'] as int);
      final s = await sessionRow(seedData['sessionId'] as int);
      expect(s['play_amount'], 30);
      expect(s['overtime_minutes'], 0);
      expect(s['overtime_amount'], 0);
      expect(s['billed_minutes'], 60);
    });

    test('دقيقة واحدة زيادة تفتح بلوكًا كاملًا (8 ج.م)', () async {
      final seedData = await seed(overrun: 1);
      await SessionRepo.end(seedData['sessionId'] as int);
      final s = await sessionRow(seedData['sessionId'] as int);
      expect(s['play_amount'], 38);
      expect(s['overtime_minutes'], 1);
      expect(s['overtime_amount'], 8);
    });

    test('تجاوز 16 دقيقة = بلوكان (16 ج.م)', () async {
      final seedData = await seed(overrun: 16);
      await SessionRepo.end(seedData['sessionId'] as int);
      final s = await sessionRow(seedData['sessionId'] as int);
      expect(s['play_amount'], 46);
      expect(s['overtime_minutes'], 16);
      expect(s['overtime_amount'], 16);
    });
  });

  group('checkout() — تحصيل/إعفاء الوقت الإضافي', () {
    test('الافتراضي: تحصيل — الإجمالي 50 (38 لعب + 12 منتجات)', () async {
      final seedData = await seed(overrun: 15, withItem: true);
      final sId = seedData['sessionId'] as int;
      await SessionRepo.end(sId);
      final invId = await SessionRepo.checkout(
        sessionId: sId,
        userId: seedData['adminId'] as int,
        userRole: 'admin',
        method: 'cash',
      );
      final inv = await invoiceRow(invId);
      expect(inv['total'], 50);
      expect(inv['play_amount'], 38);
      expect(inv['overtime_minutes'], 15);
      expect(inv['overtime_amount'], 8);
      expect(inv['overtime_charged'], 1);
      expect(inv['cash_amount'], 50);
    });

    test('الإعفاء: الإجمالي 42 (30 أساسي + 12 منتجات)، ويُسجَّل الإعفاء', () async {
      final seedData = await seed(overrun: 15, withItem: true);
      final sId = seedData['sessionId'] as int;
      await SessionRepo.end(sId);
      final invId = await SessionRepo.checkout(
        sessionId: sId,
        userId: seedData['adminId'] as int,
        userRole: 'admin',
        method: 'cash',
        chargeOvertime: false,
      );
      final inv = await invoiceRow(invId);
      expect(inv['total'], 42);
      expect(inv['play_amount'], 30);
      expect(inv['overtime_minutes'], 15);
      expect(inv['overtime_amount'], 8);
      expect(inv['overtime_charged'], 0);
      final s = await sessionRow(sId);
      expect(s['overtime_charged'], 0);
    });
  });

  group('checkout() — المقدَّم والباقي عند الدفع النقدي', () {
    test('دفع زائد إلى المحفظة: 55 مقابل 50 → نقدي 55، باقي 5 رصيدًا', () async {
      final seedData = await seed(overrun: 15, withItem: true);
      final sId = seedData['sessionId'] as int;
      await SessionRepo.end(sId);
      final invId = await SessionRepo.checkout(
        sessionId: sId,
        userId: seedData['adminId'] as int,
        userRole: 'admin',
        method: 'cash',
        tendered: 55,
        changeAction: 'wallet',
      );
      final inv = await invoiceRow(invId);
      expect(inv['total'], 50);
      expect(inv['cash_amount'], 55);
      expect(inv['tendered'], 55);
      expect(inv['change_due'], 5);
      expect(inv['change_action'], 'wallet');
      final cust = (await AppDb.db
          .query('customers', where: 'id = ?', whereArgs: [seedData['customerId']])).first;
      expect(cust['balance'], 5);
      final tx = await AppDb.db.query('balance_tx',
          where: 'customer_id = ?', whereArgs: [seedData['customerId']]);
      expect(tx.length, 1);
      expect(tx.first['kind'], 'change');
      expect(tx.first['amount'], 5);
    });

    test('دفع زائد يُسلَّم نقدًا: 55 مقابل 50 → نقدي 50، باقي 5، بلا رصيد', () async {
      final seedData = await seed(overrun: 15, withItem: true);
      final sId = seedData['sessionId'] as int;
      await SessionRepo.end(sId);
      final invId = await SessionRepo.checkout(
        sessionId: sId,
        userId: seedData['adminId'] as int,
        userRole: 'admin',
        method: 'cash',
        tendered: 55,
        changeAction: 'cash',
      );
      final inv = await invoiceRow(invId);
      expect(inv['cash_amount'], 50);
      expect(inv['change_due'], 5);
      expect(inv['change_action'], 'cash');
      final cust = (await AppDb.db
          .query('customers', where: 'id = ?', whereArgs: [seedData['customerId']])).first;
      expect(cust['balance'], 0);
    });

    test('دفع ناقص: 40 مقابل 50 → نقدي 40 والمقدَّم مسجَّل', () async {
      final seedData = await seed(overrun: 15, withItem: true);
      final sId = seedData['sessionId'] as int;
      await SessionRepo.end(sId);
      final invId = await SessionRepo.checkout(
        sessionId: sId,
        userId: seedData['adminId'] as int,
        userRole: 'admin',
        method: 'cash',
        tendered: 40,
      );
      final inv = await invoiceRow(invId);
      expect(inv['total'], 50);
      expect(inv['cash_amount'], 40);
      expect(inv['tendered'], 40);
      expect(inv['change_due'], 0);
    });

    test('إضافة الباقي إلى المحفظة بلا عميل مرفوضة', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final adminId = await AuthService.createUser('admin', '1234', 'admin', mustChange: false);
      await ShiftRepo.open(adminId, 0);
      final shift = await ShiftRepo.openShiftFor(adminId);
      final pId = await AppDb.db.insert(
          'partitions', {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': now});
      final sId = await AppDb.db.insert('sessions', {
        'partition_id': pId,
        'type': 'fixed',
        'user_id': adminId,
        'shift_id': shift!['id'],
        'players': 1,
        'start_ts': now - 75 * 60 * 1000,
        'planned_minutes': 60,
        'hourly_snapshot': 30,
        'policy_snapshot': const PricingPolicy().encode(),
        'status': 'active',
      });
      await SessionRepo.end(sId);
      await expectLater(
        SessionRepo.checkout(
          sessionId: sId,
          userId: adminId,
          userRole: 'admin',
          method: 'cash',
          tendered: 55,
          changeAction: 'wallet',
        ),
        throwsException,
      );
    });
  });

  group('الولاء — النقاط تُكتسب على الإجمالي المحصَّل شاملًا الوقت الإضافي', () {
    test('تحصيل الوقت الإضافي يكسب نقاطًا أكثر من الإعفاء', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final adminId = await AuthService.createUser('admin', '1234', 'admin', mustChange: false);
      await ShiftRepo.open(adminId, 0);
      final shift = await ShiftRepo.openShiftFor(adminId);
      final pId = await AppDb.db.insert(
          'partitions', {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': now});
      Future<int> makeSession(int custId) async {
        final sId = await AppDb.db.insert('sessions', {
          'partition_id': pId,
          'type': 'fixed',
          'customer_id': custId,
          'user_id': adminId,
          'shift_id': shift!['id'],
          'players': 1,
          'start_ts': now - 75 * 60 * 1000,
          'planned_minutes': 60,
          'hourly_snapshot': 30,
          'policy_snapshot': const PricingPolicy().encode(),
          'status': 'active',
        });
        await AppDb.db.insert(
            'session_items', {'session_id': sId, 'name': 'مياه', 'price': 12, 'qty': 1, 'ts': now});
        await SessionRepo.end(sId);
        return sId;
      }

      final c1 = await AppDb.db.insert('customers', {'name': 'عميل 1', 'created_at': now});
      final s1 = await makeSession(c1);
      await SessionRepo.checkout(sessionId: s1, userId: adminId, userRole: 'admin', method: 'cash');
      final custCharged = (await AppDb.db.query('customers', where: 'id = ?', whereArgs: [c1])).first;
      // 75 دقيقة × 10 نقاط/ساعة = 12.5، + 50 ج.م × 1 نقطة/10 ج.م = 5 → 17
      expect(custCharged['loyalty_points'], 17);

      final c2 = await AppDb.db.insert('customers', {'name': 'عميل 2', 'created_at': now});
      final s2 = await makeSession(c2);
      await SessionRepo.checkout(
          sessionId: s2, userId: adminId, userRole: 'admin', method: 'cash', chargeOvertime: false);
      final custWaived = (await AppDb.db.query('customers', where: 'id = ?', whereArgs: [c2])).first;
      // 12.5 + 42/10 = 16.7 → 16
      expect(custWaived['loyalty_points'], 16);
    });
  });
}
