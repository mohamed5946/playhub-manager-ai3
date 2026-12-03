import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/app_constants.dart';
import '../db/app_database.dart';
import '../models/diagnostics_entry.dart';
import '../db/sqlite_initializer.dart';
import '../repositories/settings_repository.dart';
import 'audit_service.dart';
import 'diagnostics_service.dart';

/// نتيجة عملية نسخ احتياطي.
class BackupResult {
  const BackupResult({
    required this.path,
    required this.success,
    required this.verified,
    this.message,
  });

  final String path;
  final bool success;
  final bool verified;
  final String? message;
}

/// النسخ الاحتياطي والاستعادة — ملف قاعدة البيانات هو وسيلة النقل الوحيدة.
class BackupService {
  BackupService({
    required AppDatabase appDatabase,
    required SettingsRepository settingsRepository,
    required AuditService audit,
    required DiagnosticsService diagnostics,
  })  : _appDatabase = appDatabase,
        _settingsRepository = settingsRepository,
        _audit = audit,
        _diagnostics = diagnostics;

  final AppDatabase _appDatabase;
  final SettingsRepository _settingsRepository;
  final AuditService _audit;
  final DiagnosticsService _diagnostics;

  /// المسار الافتراضي لمجلد النسخ الاحتياطية.
  ///
  /// مجلد فرعي باسم إصدار البرنامج (مثال: backups/1.0.4) — نسخ كل إصدار
  /// في مجلدها، فلا تختلط نسخة إصدار بقاعدة إصدار آخر عند الاستعادة،
  /// وحذف القديم (prune) يعمل داخل مجلد الإصدار الحالي فقط.
  Future<String> defaultBackupFolder() async {
    final configured =
        (await _settingsRepository.loadAppSettings()).backupFolderPath;
    final base = configured.isNotEmpty
        ? configured
        : p.join(await _appDatabaseFileDirectory(), AppConstants.backupFolderName);
    return p.join(base, AppConstants.appVersion);
  }

  Future<String> _appDatabaseFileDirectory() async {
    final directory = p.dirname(_appDatabase.filePath);
    await Directory(directory).create(recursive: true);
    return directory;
  }

  /// اسم ملف النسخة بالترقيم الزمني.
  static String buildFileName(DateTime moment) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${AppConstants.backupFilePrefix}-${moment.year}${two(moment.month)}${two(moment.day)}-${two(moment.hour)}${two(moment.minute)}.db';
  }

  /// ينشئ نسخة احتياطية ويتحقق من سلامتها.
  Future<BackupResult> createBackup(
      {String? targetPath, String actor = 'النظام'}) async {
    try {
      await _appDatabase.database.execute('PRAGMA wal_checkpoint(FULL)');
      final source = File(_appDatabase.filePath);
      if (!source.existsSync()) {
        return BackupResult(
          path: targetPath ?? '',
          success: false,
          verified: false,
          message: 'ملف قاعدة البيانات غير موجود',
        );
      }

      final destination = targetPath ??
          p.join(await defaultBackupFolder(), buildFileName(DateTime.now()));
      await Directory(p.dirname(destination)).create(recursive: true);
      await source.copy(destination);

      final verified = await verifyIntegrity(destination);
      await _audit.record(
        action: 'نسخة احتياطية',
        actor: actor,
        entityType: 'backup',
        details:
            'الملف: $destination — سلامة: ${verified ? "سليمة" : "غير سليمة"}',
      );
      await _diagnostics.log(
        level: DiagnosticsLevel.info,
        category: 'backup',
        message: 'تم إنشاء نسخة احتياطية',
        details: 'الملف: $destination',
      );

      return BackupResult(
        path: destination,
        success: true,
        verified: verified,
        message: verified
            ? 'تم إنشاء النسخة الاحتياطية والتحقق من سلامتها'
            : 'تم إنشاء النسخة الاحتياطية لكن فحص السلامة لم يمر',
      );
    } catch (error) {
      await _diagnostics.log(
        level: DiagnosticsLevel.error,
        category: 'backup',
        message: 'فشل إنشاء النسخة الاحتياطية',
        details: error.toString(),
      );
      return BackupResult(
        path: targetPath ?? '',
        success: false,
        verified: false,
        message: 'فشل إنشاء النسخة الاحتياطية: $error',
      );
    }
  }

  /// يتحقق من سلامة ملف نسخة عبر فحص سلامة SQLite.
  Future<bool> verifyIntegrity(String path) async {
    SqliteInitializer.initialize();
    final source = File(path);
    if (!source.existsSync()) {
      return false;
    }
    final temp = File('$path.verify.tmp');
    try {
      await source.copy(temp.path);
      final db = await databaseFactory.openDatabase(
        temp.path,
        options: OpenDatabaseOptions(readOnly: true),
      );
      try {
        final rows = await db.rawQuery('PRAGMA integrity_check');
        final value = rows.isEmpty ? '' : rows.first.values.first.toString();
        return value.toLowerCase() == 'ok';
      } catch (_) {
        return false;
      } finally {
        // إغلاق القاعدة دائمًا قبل حذف الملف المؤقت — وإلا يبقى الملف
        // مقفولًا على ويندوز ويفشل الحذف (يفشل اختبارا النسخة التالفة).
        await db.close();
      }
    } catch (_) {
      return false;
    } finally {
      if (temp.existsSync()) {
        await temp.delete();
      }
    }
  }

  /// يستعيد النظام من نسخة سابقة بعد التحقق من سلامتها.
  Future<bool> restoreFrom(String path, {String actor = 'النظام'}) async {
    try {
      final healthy = await verifyIntegrity(path);
      if (!healthy) {
        await _diagnostics.log(
          level: DiagnosticsLevel.error,
          category: 'backup',
          message: 'رُفضت الاستعادة: النسخة غير سليمة',
          details: path,
        );
        return false;
      }

      await _appDatabase.close();
      await File(path).copy(_appDatabase.filePath);
      await _deleteSidecarFiles();
      await _appDatabase.reopen();
      _diagnostics.attach(_appDatabase);

      await _audit.record(
        action: 'استعادة نسخة احتياطية',
        actor: actor,
        entityType: 'backup',
        details: 'الملف: $path',
      );
      await _diagnostics.log(
        level: DiagnosticsLevel.info,
        category: 'backup',
        message: 'تمت الاستعادة بنجاح',
        details: 'الملف: $path',
      );
      return true;
    } catch (error) {
      await _diagnostics.log(
        level: DiagnosticsLevel.error,
        category: 'backup',
        message: 'فشلت الاستعادة',
        details: error.toString(),
      );
      return false;
    }
  }

  Future<void> _deleteSidecarFiles() async {
    for (final suffix in <String>['-wal', '-shm', '-journal']) {
      final sidecar = File('${_appDatabase.filePath}$suffix');
      if (sidecar.existsSync()) {
        await sidecar.delete();
      }
    }
  }

  /// نسخة احتياطية يومية تلقائية مع حذف النسخ القديمة الزائدة.
  Future<BackupResult?> runAutomaticDailyBackup(
      {String actor = 'النظام'}) async {
    final settings = await _settingsRepository.loadAppSettings();
    if (!settings.autoBackupEnabled) {
      return null;
    }
    final today = DateTime.now();
    final last = settings.lastBackupDate;
    if (last != null &&
        last.year == today.year &&
        last.month == today.month &&
        last.day == today.day) {
      return null;
    }
    final result = await createBackup(actor: actor);
    if (result.success) {
      await _settingsRepository.saveAppSettings(
        settings.copyWith(lastBackupDate: DateTime.now()),
      );
      await pruneOldBackups(settings.backupRetentionCount);
    }
    return result;
  }

  /// يحتفظ بعدد النسخ المحدد فقط.
  Future<int> pruneOldBackups(int keepCount) async {
    if (keepCount <= 0) {
      return 0;
    }
    final folder = Directory(await defaultBackupFolder());
    if (!folder.existsSync()) {
      return 0;
    }
    final files = folder
        .listSync()
        .whereType<File>()
        .where((file) =>
            p.basename(file.path).startsWith(AppConstants.backupFilePrefix))
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    var removed = 0;
    for (final file in files.skip(keepCount)) {
      await file.delete();
      removed++;
    }
    return removed;
  }
}
