import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/repos/maintenance_repo.dart';

/// v1.3.1 — منطق أيدي التحكم ضد قاعدة بيانات حقيقية (مؤقتة):
/// التعيين حسب الوحدة، وزيادة/تقليل العدد الإجمالي، ومنع النقصان الآمن.
void main() {
  test('controllersForPartition + setControllerCount on a real DB', () async {
    final dir = await Directory.systemTemp.createTemp('ph131');
    await AppDb.open('${dir.path}/t.db');
    try {
      await AppDb.db.insert('partitions', {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': 0});
      await AppDb.db.insert('partitions', {'name': 'Partition 2', 'device_type': 'PS4', 'created_at': 0});
      for (var i = 1; i <= 4; i++) {
        await AppDb.db
            .insert('controllers', {'code': '$i', 'partition_id': i <= 2 ? 1 : 2, 'status': 'ok'});
      }

      final p1 = await MaintenanceRepo.controllersForPartition(1);
      expect([for (final c in p1) c['code']], ['1', '2']);
      final p2 = await MaintenanceRepo.controllersForPartition(2);
      expect([for (final c in p2) c['code']], ['3', '4']);

      // الزيادة 4 ← 6 تنشئ 5 و 6 دون وحدة.
      final r1 = await MaintenanceRepo.setControllerCount(6);
      expect((r1.added, r1.removed), (2, 0));
      expect(await MaintenanceRepo.maxControllerNumber(), 6);
      final all = await MaintenanceRepo.controllers();
      expect([for (final c in all) c['code']], ['1', '2', '3', '4', '5', '6']);

      // النقصان 6 ← 5 يحذف 6 فقط (غير معيّنة).
      final r2 = await MaintenanceRepo.setControllerCount(5);
      expect((r2.added, r2.removed), (0, 1));
      expect(await MaintenanceRepo.maxControllerNumber(), 5);

      // النقصان 5 ← 3 مرفوض: الدراع 4 معيّنة لوحدة.
      await expectLater(MaintenanceRepo.setControllerCount(3), throwsException);
      expect(await MaintenanceRepo.maxControllerNumber(), 5);

      // العدد نفسه لا يغيّر شيئًا.
      final r3 = await MaintenanceRepo.setControllerCount(5);
      expect((r3.added, r3.removed), (0, 0));

      // حدود غير صالحة مرفوضة.
      await expectLater(MaintenanceRepo.setControllerCount(0), throwsException);
      await expectLater(MaintenanceRepo.setControllerCount(100), throwsException);
    } finally {
      await AppDb.close();
      await dir.delete(recursive: true);
    }
  });

  test('controllers() returns codes in numeric order (2 before 10)', () async {
    final dir = await Directory.systemTemp.createTemp('ph132-sort');
    await AppDb.open('${dir.path}/t.db');
    try {
      // إدخال بترتيب مختلط عمدًا، وفيه رقم من خانتين.
      for (final code in ['10', '2', '1', '3']) {
        await AppDb.db.insert('controllers', {'code': code, 'partition_id': null, 'status': 'ok'});
      }
      final all = await MaintenanceRepo.controllers();
      // لقطة v1.3.1 أظهرت الترتيب النصي الخاطئ (1، 10، 2، 3).
      expect([for (final c in all) c['code']], ['1', '2', '3', '10']);
    } finally {
      await AppDb.close();
      await dir.delete(recursive: true);
    }
  });

  test('availableReplacements excludes the session partition and faulty controllers', () async {
    final dir = await Directory.systemTemp.createTemp('ph131b');
    await AppDb.open('${dir.path}/t.db');
    try {
      await AppDb.db.insert('partitions', {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': 0});
      await AppDb.db.insert('partitions', {'name': 'Partition 2', 'device_type': 'PS4', 'created_at': 0});
      await AppDb.db.insert('partitions', {'name': 'Partition 3', 'device_type': 'PS4', 'created_at': 0});
      await AppDb.db.insert('users',
          {'username': 'admin', 'password_hash': 'x', 'salt': 'y', 'role': 'admin', 'created_at': 0});
      for (var i = 1; i <= 6; i++) {
        await AppDb.db.insert('controllers',
            {'code': '$i', 'partition_id': i <= 2 ? 1 : (i <= 4 ? 2 : 3), 'status': i == 4 ? 'faulty' : 'ok'});
      }
      // جلسة نشطة على الوحدة 1.
      await AppDb.db.insert('sessions', {
        'partition_id': 1,
        'type': 'payg',
        'user_id': 1,
        'players': 1,
        'start_ts': 0,
        'hourly_snapshot': 30,
        'policy_snapshot': '{}',
        'status': 'active',
      });
      final reps = await MaintenanceRepo.availableReplacements(excludePartitionId: 1, excludeIds: [2]);
      // 3 سليمة من الوحدة 2؛ 4 معطّلة؛ 5 و 6 من الوحدة 3.
      expect([for (final c in reps) c['code']], ['3', '5', '6']);
    } finally {
      await AppDb.close();
      await dir.delete(recursive: true);
    }
  });
}
