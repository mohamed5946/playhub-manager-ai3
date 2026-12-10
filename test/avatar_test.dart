import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/avatars.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// v1.3.4 — الأفاتار: 1–6 للجميع، 7 (المدير) للأدمن فقط، وتُحفظ لكل مستخدم.
void main() {
  test('avatar choice: employees get 1-6, admin gets all 7, boss blocked for staff', () async {
    expect(avatarKeysForRole('admin').length, 7);
    expect(avatarKeysForRole('admin'), contains(kAvatarBossKey));
    expect(avatarKeysForRole('cashier').length, 6);
    expect(avatarKeysForRole('cashier'), isNot(contains(kAvatarBossKey)));
    expect(avatarKeysForRole('manager').length, 6);

    final dir = await Directory.systemTemp.createTemp('ph134av');
    await AppDb.open('${dir.path}/t.db');
    try {
      final admin = await AuthService.createUser('mohamed', 'pass1234', 'admin', mustChange: false);
      final cashier = await AuthService.createUser('kashier1', 'pass1234', 'cashier', mustChange: false);

      // موظف يختار شخصية عادية → تُحفظ وتظهر عند الدخول.
      await AuthService.setAvatar(cashier, 'char-3');
      final logged = await AuthService.login('kashier1', 'pass1234');
      expect(logged.user!.avatar, 'char-3');

      // البوس مرفوض للموظف حتى لو طُلب من الخدمة مباشرة.
      expect(() => AuthService.setAvatar(cashier, 'char-7'), throwsException);
      final still = await AuthService.login('kashier1', 'pass1234');
      expect(still.user!.avatar, 'char-3');

      // الأدمن يختار البوس.
      await AuthService.setAvatar(admin, 'char-7');
      final adminLogged = await AuthService.login('mohamed', 'pass1234');
      expect(adminLogged.user!.avatar, 'char-7');

      // مفتاح غير معروف مرفوض.
      expect(() => AuthService.setAvatar(admin, 'char-99'), throwsException);
    } finally {
      await AppDb.close();
    }
  });

  test('migration v4 -> v5 adds avatar column and keeps existing users', () async {
    final dir = await Directory.systemTemp.createTemp('ph134avmig');
    final path = '${dir.path}/old.db';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // قاعدة v4 يدويًا: جدول users بدون عمود avatar.
    final v4 = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 4,
        onCreate: (d, v) async {
          await d.execute('''CREATE TABLE users(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT NOT NULL UNIQUE,
            password_hash TEXT NOT NULL,
            salt TEXT NOT NULL,
            role TEXT NOT NULL,
            must_change INTEGER NOT NULL DEFAULT 1,
            active INTEGER NOT NULL DEFAULT 1,
            pin_hash TEXT,
            created_at INTEGER NOT NULL)''');
          await d.execute('CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)');
        },
      ),
    );
    await v4.insert('users', {
      'username': 'mohamed',
      'password_hash': 'x',
      'salt': 'y',
      'role': 'admin',
      'created_at': 0,
    });
    await v4.close();

    await AppDb.open(path);
    try {
      final rows = await AppDb.db.query('users');
      expect(rows.length, 1);
      expect(rows.first['username'], 'mohamed');
      expect(rows.first.containsKey('avatar'), true);
      expect(rows.first['avatar'], isNull);
      // والعمود الجديد يعمل فورًا.
      await AuthService.setAvatar(rows.first['id'] as int, 'char-1');
      final after = await AppDb.db.query('users');
      expect(after.first['avatar'], 'char-1');
    } finally {
      await AppDb.close();
    }
  });
}
