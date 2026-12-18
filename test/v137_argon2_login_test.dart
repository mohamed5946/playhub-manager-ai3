import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/services/auth_service.dart';

/// v1.3.7 — ترقية هاش دخول الباسورد من SHA-256 المكرر إلى Argon2id:
/// الجديد Argon2id فورًا، والقديم يفضل شغال ويترقى تلقائيًا أول دخول
/// ناجح لصاحبه، من غير ما حد يتقفل بره ومن غير حذف بيانات.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph137-argon');
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  /// حساب بصيغة ما قبل v1.3.7 بالضبط: SHA-256 مكرر + Salt منفصل.
  Future<int> seedLegacyUser(String username, String password) {
    const salt = 'legacy-salt-for-test';
    return AppDb.db.insert('users', {
      'username': username,
      'password_hash': AuthService.legacyHash(password, salt),
      'salt': salt,
      'role': 'cashier',
      'must_change': 0,
      'active': 1,
      'created_at': 0,
    });
  }

  Future<Map<String, Object?>> rowOf(String username) async =>
      (await AppDb.db.query('users', where: 'username = ?', whereArgs: [username])).first;

  test('دخول قديم ناجح يرقّي الهاش فعليًا في القاعدة إلى Argon2id', () async {
    await seedLegacyUser('oldcashier', 'pass1234');
    final before = await rowOf('oldcashier');
    expect((before['password_hash'] as String).startsWith(r'$argon2id$'), isFalse);

    final r = await AuthService.login('oldcashier', 'pass1234');
    expect(r.status, LoginStatus.ok);

    final after = await rowOf('oldcashier');
    expect((after['password_hash'] as String).startsWith(r'$argon2id$v=19$'), isTrue);
    expect(after['salt'], '');
    expect(after['password_hash'], isNot(before['password_hash']));
  });

  test('الدخول بعد الترقية شغال بنفس الباسورد', () async {
    await seedLegacyUser('oldcashier', 'pass1234');
    expect((await AuthService.login('oldcashier', 'pass1234')).status, LoginStatus.ok);
    expect((await AuthService.login('oldcashier', 'pass1234')).status, LoginStatus.ok);
  });

  test('باسورد غلط قبل الترقية مرفوض ولا يرقّي شيئًا', () async {
    await seedLegacyUser('oldcashier', 'pass1234');
    final before = await rowOf('oldcashier');
    expect((await AuthService.login('oldcashier', 'wrongpass')).status,
        LoginStatus.badCredentials);
    final after = await rowOf('oldcashier');
    expect(after['password_hash'], before['password_hash']);
    expect(after['salt'], before['salt']);
  });

  test('باسورد غلط بعد الترقية مرفوض', () async {
    await seedLegacyUser('oldcashier', 'pass1234');
    expect((await AuthService.login('oldcashier', 'pass1234')).status, LoginStatus.ok);
    expect((await AuthService.login('oldcashier', 'wrongpass')).status,
        LoginStatus.badCredentials);
  });

  test('إنشاء حساب جديد بهاش Argon2id فورًا ويدخل به', () async {
    await AuthService.createUser('newcashier', 'pass1234', 'cashier', mustChange: false);
    final row = await rowOf('newcashier');
    expect((row['password_hash'] as String).startsWith(r'$argon2id$v=19$'), isTrue);
    expect(row['salt'], '');
    expect((await AuthService.login('newcashier', 'pass1234')).status, LoginStatus.ok);
    expect((await AuthService.login('newcashier', 'wrongpass')).status,
        LoginStatus.badCredentials);
  });

  test('تغيير وإعادة تعيين الباسورد لحساب قديم يكتبان Argon2id', () async {
    final id = await seedLegacyUser('oldcashier', 'pass1234');
    await AuthService.changePassword(id, 'newpass99');
    var row = await rowOf('oldcashier');
    expect((row['password_hash'] as String).startsWith(r'$argon2id$'), isTrue);
    expect((await AuthService.login('oldcashier', 'newpass99')).status, LoginStatus.ok);
    expect((await AuthService.login('oldcashier', 'pass1234')).status,
        LoginStatus.badCredentials);

    await AuthService.resetPassword(id, 'temppass1', 'oldcashier');
    row = await rowOf('oldcashier');
    expect((row['password_hash'] as String).startsWith(r'$argon2id$'), isTrue);
    expect(row['must_change'], 1);
    expect((await AuthService.login('oldcashier', 'temppass1')).status, LoginStatus.ok);
  });

  test('مفتاح إعدادات قديم: غلط مرفوض، وصح يرقّيه إلى Argon2id', () async {
    const salt = 'legacy-admin-salt';
    await Settings.set('admin_salt', salt);
    await Settings.set('admin_hash', AuthService.legacyHash('adminpass', salt));

    expect(await AuthService.verifyAdminPassword('wrongpass'), isFalse);
    expect(Settings.get('admin_hash').startsWith(r'$argon2id$'), isFalse);

    expect(await AuthService.verifyAdminPassword('adminpass'), isTrue);
    expect(Settings.get('admin_hash').startsWith(r'$argon2id$v=19$'), isTrue);
    expect(Settings.get('admin_salt'), '');

    expect(await AuthService.verifyAdminPassword('adminpass'), isTrue);
    expect(await AuthService.verifyAdminPassword('wrongpass'), isFalse);
  });

  test('مفتاح إعدادات جديد يُحفظ Argon2id فورًا', () async {
    await AuthService.setAdminPassword('adminpass');
    expect(Settings.get('admin_hash').startsWith(r'$argon2id$v=19$'), isTrue);
    expect(await AuthService.verifyAdminPassword('adminpass'), isTrue);
    expect(await AuthService.verifyAdminPassword('wrongpass'), isFalse);
  });
}
