import 'dart:io';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';

class BackupResult {
  final bool ok;
  final String? path;
  final String? error;
  const BackupResult(this.ok, {this.path, this.error});
}

class BackupService {
  static Future<String> dir() async {
    var d = Settings.get('backup_dir');
    if (d.isEmpty) {
      final docs = await getApplicationDocumentsDirectory();
      d = p.join(docs.path, 'PlayHub', 'Backups');
    }
    final dd = Directory(d);
    if (!dd.existsSync()) dd.createSync(recursive: true);
    return d;
  }

  static Future<bool> verify(String path) async {
    Database? d;
    try {
      d = await databaseFactoryFfi.openDatabase(path, options: OpenDatabaseOptions(readOnly: true));
      final r = await d.rawQuery('PRAGMA integrity_check');
      final ok = r.isNotEmpty && r.first.values.first == 'ok';
      if (!ok) return false;
      final t = await d.rawQuery("SELECT name FROM sqlite_master WHERE name = 'settings'");
      return t.isNotEmpty;
    } catch (_) {
      return false;
    } finally {
      await d?.close();
    }
  }

  static Future<BackupResult> create({bool manual = false}) async {
    try {
      final target = await dir();
      await AppDb.db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
      final name = 'playhub_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.db';
      final dest = p.join(target, name);
      await File(AppDb.path).copy(dest);
      if (!await verify(dest)) {
        await File(dest).delete();
        throw Exception('فشل التحقق من سلامة النسخة');
      }
      await Settings.set('last_backup_ts', DateTime.now().millisecondsSinceEpoch.toString());
      await Settings.set('last_backup_ok', '1');
      await _prune(target);
      await Diag.info('backup', 'تم إنشاء نسخة احتياطية ${manual ? "يدوية" : "تلقائية"}');
      return BackupResult(true, path: dest);
    } catch (e) {
      await Settings.set('last_backup_ok', '0');
      await Diag.error('backup', 'فشل النسخ الاحتياطي: $e');
      return BackupResult(false, error: e.toString().replaceFirst('Exception: ', ''));
    }
  }

  static Future<void> _prune(String target) async {
    final keep = Settings.getI('backup_keep').clamp(1, 365);
    final files = await list();
    for (var i = keep; i < files.length; i++) {
      try {
        await File(files[i].path).delete();
      } catch (_) {}
    }
  }

  /// الأحدث أولًا. قراءة غير متزامنة: listSync/lastModifiedSync كانا
  /// يحجبان خيط الواجهة مع كل إعادة بناء لصفحة النسخ الاحتياطي.
  static Future<List<File>> list() async {
    final d = Directory(await dir());
    final fs = <File>[];
    await for (final e in d.list()) {
      if (e is File &&
          p.basename(e.path).startsWith('playhub_') &&
          e.path.endsWith('.db')) {
        fs.add(e);
      }
    }
    final stamps = <String, DateTime>{};
    for (final f in fs) {
      stamps[f.path] = (await f.stat()).modified;
    }
    fs.sort((a, b) => stamps[b.path]!.compareTo(stamps[a.path]!));
    return fs;
  }

  /// حذف نسخة احتياطية واحدة بعينها (طلب محمد 19 ديسمبر) — لا يقبل
  /// إلا ملف نسخة داخل مجلد النسخ نفسه، ويسجّل في التدقيق.
  static Future<bool> deleteOne(String path) async {
    final name = p.basename(path);
    if (!name.startsWith('playhub_') || !name.endsWith('.db')) return false;
    final target = await dir();
    if (p.dirname(p.absolute(path)) != p.absolute(target)) return false;
    final f = File(path);
    if (!await f.exists()) return false;
    await f.delete();
    await Audit.log('حذف نسخة احتياطية', entity: name);
    await Diag.info('backup', 'حُذفت نسخة احتياطية $name');
    return true;
  }

  /// نسخة تلقائية يومية: تُنفَّذ عند التشغيل وبعدها دوريًا إن لم تُنشأ نسخة اليوم.
  static Future<void> autoIfDue() async {
    if (!Settings.getB('auto_backup')) return;
    final last = int.tryParse(Settings.get('last_backup_ts')) ?? 0;
    final lastDay = DateTime.fromMillisecondsSinceEpoch(last);
    final now = DateTime.now();
    final sameDay = lastDay.year == now.year && lastDay.month == now.month && lastDay.day == now.day;
    if (!sameDay) await create();
  }

  /// استعادة كاملة من نسخة سابقة، بعد التحقق منها وأخذ نسخة أمان من الحالية.
  static Future<BackupResult> restore(String path) async {
    try {
      if (!await verify(path)) throw Exception('الملف ليس نسخة سليمة من PlayHub');
      await create();
      await Audit.log('استعادة نسخة احتياطية', entity: p.basename(path));
      final dbPath = AppDb.path;
      await AppDb.close();
      for (final ext in ['-wal', '-shm']) {
        final f = File('$dbPath$ext');
        if (f.existsSync()) f.deleteSync();
      }
      await File(path).copy(dbPath);
      await AppDb.open(dbPath);
      await Settings.load();
      return BackupResult(true, path: path);
    } catch (e) {
      try {
        await AppDb.open(AppDb.path);
        await Settings.load();
      } catch (_) {}
      return BackupResult(false, error: e.toString().replaceFirst('Exception: ', ''));
    }
  }
}
