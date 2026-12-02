import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/repositories/audit_repository.dart';
import 'package:playhub_manager/src/data/models/product_category.dart';
import 'package:playhub_manager/src/data/repositories/product_repository.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/services/audit_service.dart';
import 'package:playhub_manager/src/data/services/backup_service.dart';
import 'package:playhub_manager/src/data/services/diagnostics_service.dart';

void main() {
  late Directory directory;
  late AppDatabase database;
  late BackupService backup;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('playhub_backup_test');
    database = await AppDatabase.open(
      filePath: p.join(directory.path, 'playhub.db'),
    );
    final diagnostics = DiagnosticsService();
    diagnostics.attach(database);
    backup = BackupService(
      appDatabase: database,
      settingsRepository: SettingsRepository(database),
      audit: AuditService(
        repository: AuditRepository(database),
        diagnostics: diagnostics,
      ),
      diagnostics: diagnostics,
    );
  });

  tearDown(() async {
    await database.close();
    if (directory.existsSync()) {
      await directory.delete(recursive: true);
    }
  });

  test('النسخة الاحتياطية تُنشأ ويُتحقق من سلامتها', () async {
    final result = await backup.createBackup();

    expect(result.success, isTrue);
    expect(result.verified, isTrue);
    expect(File(result.path).existsSync(), isTrue);
  });

  test('ملف تالف يُرفض في فحص السلامة', () async {
    final broken = File(p.join(directory.path, 'broken.db'));
    await broken.writeAsString('هذه ليست قاعدة بيانات');

    expect(await backup.verifyIntegrity(broken.path), isFalse);
  });

  test('الاستعادة تُرجع البيانات المحفوظة في النسخة', () async {
    final products = ProductRepository(database);
    await products.create(
      name: 'شاي',
      category: ProductCategory.hotDrinks,
      salePrice: 500,
    );

    final result = await backup.createBackup();

    await products.create(
      name: 'صنف بعد النسخة',
      category: ProductCategory.snacks,
      salePrice: 700,
    );
    expect((await products.listAll()).length, 2);

    final restored = await backup.restoreFrom(result.path);

    expect(restored, isTrue);
    final after = await ProductRepository(database).listAll();
    expect(after.length, 1);
    expect(after.first.name, 'شاي');
  });

  test('نسخة تالفة لا تُستعاد', () async {
    final broken = File(p.join(directory.path, 'broken.db'));
    await broken.writeAsString('ملف تالف');

    final restored = await backup.restoreFrom(broken.path);

    expect(restored, isFalse);
  });

  test('اسم ملف النسخة يحمل التاريخ والوقت', () {
    final name = BackupService.buildFileName(DateTime(2026, 3, 7, 9, 5));

    expect(name, 'playhub-backup-20260307-0905.db');
  });
}
