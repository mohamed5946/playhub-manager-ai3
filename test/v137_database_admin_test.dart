import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/services/backup_service.dart';
import 'package:playhub_manager/services/database_admin_service.dart';

/// قسم قاعدة البيانات: عرض الجداول والصفوف بقيم حساسة مقنّعة،
/// وحذف القاعدة بتأكيد مكتوب حرفيًا وبعد نسخة احتياطية إلزامية.
/// كل البيانات هنا بيانات تيست في قاعدة مؤقتة — لا بيانات حقيقية،
/// والنسخة الاحتياطية في التيست تُستبدل بـ backupOverride يكتب
/// ملفًا حقيقيًا في مجلد التيست (BackupService يعتمد على
/// path_provider غير المتاح هنا).
void main() {
  group('قاعدة بيانات حقيقية مؤقتة', () {
    late Directory dir;

    Future<void> seedUser() async {
      await AppDb.db.insert('users', {
        'username': 'admin',
        'password_hash': 'SECRET_PASSWORD_HASH',
        'salt': 'SECRET_SALT',
        'pin_hash': 'SECRET_PIN_HASH',
        'role': 'admin',
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
    }

    /// نسخة احتياطية تيست حقيقية: نسخ ملف القاعدة كما هو.
    Future<BackupResult> fakeBackup() async {
      await AppDb.db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      final dest = '${dir.path}/backup_before_wipe.db';
      await File(AppDb.path).copy(dest);
      return BackupResult(true, path: dest);
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ph137db');
      await AppDb.open('${dir.path}/t.db');
      await Settings.load();
    });

    tearDown(() async {
      await AppDb.close();
      await dir.delete(recursive: true);
    });

    test('tables ترجع الجداول بعدد صفوفها وبلا sqlite_sequence', () async {
      await seedUser();
      final tables = await DatabaseAdminService.tables();
      final byName = {for (final t in tables) t.name: t.rowCount};

      expect(byName.keys, contains('users'));
      expect(byName.keys, contains('settings'));
      expect(byName.keys, isNot(contains('sqlite_sequence')));
      expect(byName['users'], 1);
      expect(byName['customers'], 0);
    });

    test('tableRows تقنّع password_hash وsalt وpin_hash ولا تسرّب أي سر',
        () async {
      await seedUser();
      await Settings.set('admin_hash', 'SECRET_ADMIN_HASH');
      await Settings.set('shop_name', 'PlayHub Test');

      final data = await DatabaseAdminService.tableRows('users');
      expect(data.columns, contains('password_hash'));
      expect(data.totalRows, 1);
      expect(data.rows, hasLength(1));
      final row = data.rows.single;
      expect(row['username'], 'admin', reason: 'غير الحساس يظهر كما هو');
      expect(row['password_hash'], DatabaseAdminService.maskedValue);
      expect(row['salt'], DatabaseAdminService.maskedValue);
      expect(row['pin_hash'], DatabaseAdminService.maskedValue);
      expect(row.values.join(' '), isNot(contains('SECRET')));

      // جدول settings: البصمة في عمود value والمفتاح admin_hash —
      // تُقنّع رغم أن اسم العمود بريء، وغير الحساس يظهر.
      final settings = await DatabaseAdminService.tableRows('settings');
      final byKey = {for (final r in settings.rows) r['key']: r['value']};
      expect(byKey['admin_hash'], DatabaseAdminService.maskedValue);
      expect(byKey['shop_name'], 'PlayHub Test');
    });

    test('tableRows ترفض اسمًا غريبًا أو محاولة حقن قبل أي استعلام', () async {
      await seedUser();
      await expectLater(
        DatabaseAdminService.tableRows('users; DROP TABLE users'),
        throwsArgumentError,
      );
      await expectLater(
        DatabaseAdminService.tableRows('no_such_table'),
        throwsArgumentError,
      );
      // الجدول سليم وصفّه موجود بعد المحاولتين.
      final tables = await DatabaseAdminService.tables();
      expect(tables.singleWhere((t) => t.name == 'users').rowCount, 1);
    });

    test('wipe بنص غلط يرفض قبل النسخة الاحتياطية ولا يمسّ شيئًا', () async {
      await seedUser();
      var backupAttempted = false;
      final result = await DatabaseAdminService.wipeDatabase(
        typedConfirm: 'حذف',
        backupOverride: () async {
          backupAttempted = true;
          return fakeBackup();
        },
      );

      expect(result.ok, isFalse);
      expect(result.error, isNotNull);
      expect(backupAttempted, isFalse,
          reason: 'الرفض قبل أي خطوة — حتى النسخة الاحتياطية');
      final tables = await DatabaseAdminService.tables();
      expect(tables.singleWhere((t) => t.name == 'users').rowCount, 1);
    });

    test('wipe يقف لو فشلت النسخة الاحتياطية والبيانات تبقى', () async {
      await seedUser();
      final result = await DatabaseAdminService.wipeDatabase(
        typedConfirm: DatabaseAdminService.wipeConfirmText,
        backupOverride: () async =>
            const BackupResult(false, error: 'قرص ممتلئ (تيست)'),
      );

      expect(result.ok, isFalse);
      expect(result.error, contains('فشلت النسخة الاحتياطية'));
      final tables = await DatabaseAdminService.tables();
      expect(tables.singleWhere((t) => t.name == 'users').rowCount, 1,
          reason: 'لا حذف بلا نسخة احتياطية ناجحة');
    });

    test('wipe بنص صح يمسح ويرجع قاعدة فارغة مع نسخة احتياطية موجودة',
        () async {
      await seedUser();
      await AppDb.db.insert('customers', {
        'name': 'عميل تيست',
        'created_at': DateTime.now().millisecondsSinceEpoch,
      });
      await Settings.set('setup_done', '1');
      await Settings.set('admin_hash', 'SECRET_ADMIN_HASH');
      expect(Settings.setupDone, isTrue);

      final result = await DatabaseAdminService.wipeDatabase(
        typedConfirm: DatabaseAdminService.wipeConfirmText,
        backupOverride: fakeBackup,
      );

      expect(result.ok, isTrue, reason: '${result.error}');
      expect(result.backupPath, isNotNull);
      final backupFile = File(result.backupPath!);
      expect(backupFile.existsSync(), isTrue,
          reason: 'ملف النسخة الاحتياطية موجود فعلًا');
      expect(backupFile.lengthSync(), greaterThan(0));
      expect(await BackupService.verify(result.backupPath!), isTrue,
          reason: 'النسخة سليمة وقابلة للاستعادة');

      // القاعدة الجديدة فارغة: لا حسابات ولا عملاء ولا إعداد مكتمل،
      // والذاكرة المؤقتة للإعدادات اتصفّرت مع Settings.load.
      final tables = await DatabaseAdminService.tables();
      final byName = {for (final t in tables) t.name: t.rowCount};
      expect(byName['users'], 0);
      expect(byName['customers'], 0);
      expect(Settings.setupDone, isFalse);
      expect(Settings.get('admin_hash'), isEmpty);

      final users = await DatabaseAdminService.tableRows('users');
      expect(users.rows, isEmpty);
      expect(users.columns, contains('password_hash'),
          reason: 'المخطط اتنشأ من جديد بأعمدته');

      // والقاعدة الجديدة شغالة: إدخال حساب إعداد أول ينجح.
      await seedUser();
      final after = await DatabaseAdminService.tables();
      expect(after.singleWhere((t) => t.name == 'users').rowCount, 1);
    });
  });
}
