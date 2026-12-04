import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:playhub_manager/src/core/app_constants.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/repositories/audit_repository.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/services/audit_service.dart';
import 'package:playhub_manager/src/data/services/backup_service.dart';
import 'package:playhub_manager/src/data/services/diagnostics_service.dart';

void main() {
  late Directory directory;
  late AppDatabase database;
  late BackupService backup;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('playhub_backup_v_test');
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

  test('النسخ تذهب إلى مجلد فرعي باسم إصدار البرنامج', () async {
    final folder = await backup.defaultBackupFolder();
    expect(folder.endsWith(AppConstants.appVersion), isTrue);
    expect(AppConstants.appVersion, '1.0.6.1');

    final result = await backup.createBackup();
    expect(result.success, isTrue);
    expect(
      p.dirname(result.path),
      p.join(directory.path, AppConstants.backupFolderName, AppConstants.appVersion),
    );
    expect(File(result.path).existsSync(), isTrue);
  });

  test('حذف القديم يعمل داخل مجلد الإصدار فقط', () async {
    // 5 نسخ في مجلد الإصدار الحالي + نسخة قديمة خارج المجلد المُصدَر.
    final versioned = Directory(await backup.defaultBackupFolder());
    await versioned.create(recursive: true);
    for (var i = 0; i < 5; i++) {
      final file = File(
        p.join(versioned.path, 'playhub-backup-2026010${i + 1}-1200.db'),
      );
      await file.writeAsString('x');
    }
    final legacy = File(
      p.join(
        directory.path,
        AppConstants.backupFolderName,
        'playhub-backup-20250101-1200.db',
      ),
    );
    await legacy.create(recursive: true);
    await legacy.writeAsString('x');

    final removed = await backup.pruneOldBackups(2);
    expect(removed, 3);
    final remaining = versioned
        .listSync()
        .whereType<File>()
        .map((file) => p.basename(file.path))
        .toList();
    expect(remaining.length, 2);
    // النسخة القديمة خارج مجلد الإصدار لا تُمسّ.
    expect(legacy.existsSync(), isTrue);
  });
}
