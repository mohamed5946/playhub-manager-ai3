import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/repos/session_repo.dart';
import 'package:playhub_manager/repos/shift_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/pricing.dart';

/// باقة ساعة + جلسة ساعتين = يدفع ساعة واحدة نقدًا والباقة تخلص.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph138pkg');
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
  });
  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  test('باقة 60 دقيقة تغطي ساعة من جلسة 120 — نقدي ساعة والباقة صفر',
      () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final adminId =
        await AuthService.createUser('admin', '1234', 'admin', mustChange: false);
    await ShiftRepo.open(adminId, 0);
    final shift = await ShiftRepo.openShiftFor(adminId);
    final pId = await AppDb.db.insert('partitions',
        {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': now});
    final custId = await AppDb.db
        .insert('customers', {'name': 'محمد', 'created_at': now});
    final pkgId = await AppDb.db.insert('packages', {
      'name': 'la',
      'kind': 'hours',
      'price': 35,
      'hours': 1,
    });
    final cpId = await AppDb.db.insert('customer_packages', {
      'customer_id': custId,
      'package_id': pkgId,
      'remaining_minutes': 60,
      'status': 'active',
      'created_at': now,
    });
    final sId = await AppDb.db.insert('sessions', {
      'partition_id': pId,
      'type': 'fixed',
      'customer_id': custId,
      'user_id': adminId,
      'shift_id': shift!['id'],
      'players': 1,
      'start_ts': now - 120 * 60 * 1000,
      'planned_minutes': 120,
      'hourly_snapshot': 35,
      'policy_snapshot': const PricingPolicy().encode(),
      'status': 'active',
    });
    await SessionRepo.end(sId);
    final ended =
        (await AppDb.db.query('sessions', where: 'id = ?', whereArgs: [sId]))
            .first;
    expect(ended['play_amount'], 70);
    expect(ended['billed_minutes'], 120);

    final invId = await SessionRepo.checkout(
      sessionId: sId,
      userId: adminId,
      userRole: 'admin',
      method: 'package',
      customerPackageId: cpId,
    );
    final inv =
        (await AppDb.db.query('invoices', where: 'id = ?', whereArgs: [invId]))
            .first;
    expect(inv['total'], 35, reason: 'يدفع ساعة واحدة بس');
    expect(inv['cash_amount'], 35);
    expect(inv['method'], 'package');
    final cp = (await AppDb.db
            .query('customer_packages', where: 'id = ?', whereArgs: [cpId]))
        .first;
    expect(cp['remaining_minutes'], 0, reason: 'الباقة خلصت');
    expect(cp['status'], 'used');
    final s =
        (await AppDb.db.query('sessions', where: 'id = ?', whereArgs: [sId]))
            .first;
    expect(s['package_minutes_used'], 60);
    expect(s['status'], 'paid');
  });
}
