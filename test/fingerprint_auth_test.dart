import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/services/auth_service.dart';

/// v1.3.4 — البصمة للأدمن فقط: أي إصبع مسجّل في Windows Hello يفتح،
/// لذلك لا يدخل بالبصمة إلا حساب role == 'admin' النشط.
void main() {
  test('fingerprint login is admin-only', () async {
    final dir = await Directory.systemTemp.createTemp('ph134fp');
    await AppDb.open('${dir.path}/t.db');
    try {
      final admin = await AuthService.createUser('mohamed', 'pass1234', 'admin', mustChange: false);
      await AuthService.createUser('mhamed', 'pass1234', 'manager', mustChange: false);
      await AuthService.createUser('kashier1', 'pass1234', 'cashier', mustChange: false);
      final stopped = await AuthService.createUser('oldadmin', 'pass1234', 'admin', mustChange: false);
      await AppDb.db.update('users', {'active': 0}, where: 'id = ?', whereArgs: [stopped]);

      expect(await AuthService.isAdminUser('mohamed'), true);
      expect(await AuthService.isAdminUser('mhamed'), false);
      expect(await AuthService.isAdminUser('kashier1'), false);
      expect(await AuthService.isAdminUser('oldadmin'), false);
      expect(await AuthService.isAdminUser('ghost'), false);

      final ok = await AuthService.loginAsOwnerViaBiometric('mohamed');
      expect(ok.status, LoginStatus.ok);
      expect(ok.user!.id, admin);
      expect(ok.user!.role, 'admin');

      expect((await AuthService.loginAsOwnerViaBiometric('mhamed')).status, LoginStatus.badCredentials);
      expect((await AuthService.loginAsOwnerViaBiometric('kashier1')).status, LoginStatus.badCredentials);
      expect((await AuthService.loginAsOwnerViaBiometric('ghost')).status, LoginStatus.badCredentials);
      expect((await AuthService.loginAsOwnerViaBiometric('oldadmin')).status, LoginStatus.inactive);
    } finally {
      await AppDb.close();
    }
  });
}
