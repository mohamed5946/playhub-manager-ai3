import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';
import 'backup_service.dart';

/// جدول واحد في قاعدة البيانات وعدد صفوفه الحالي.
class DbTableInfo {
  final String name;
  final int rowCount;
  const DbTableInfo(this.name, this.rowCount);
}

/// محتوى جدول للعرض: أسماء الأعمدة وصفوف مقنّعة القيم الحساسة.
/// [totalRows] هو العدد الكلي في الجدول، و[rows] أول [limit] صفًا فقط.
class DbTableData {
  final String name;
  final List<String> columns;
  final List<Map<String, Object?>> rows;
  final int totalRows;
  final int limit;
  const DbTableData({
    required this.name,
    required this.columns,
    required this.rows,
    required this.totalRows,
    required this.limit,
  });

  bool get truncated => totalRows > rows.length;
}

/// نتيجة حذف قاعدة البيانات — [backupPath] مسار النسخة الاحتياطية
/// التي أُخذت قبل الحذف (موجود حتى لو فشل الحذف بعد أخذها).
class WipeDatabaseResult {
  final bool ok;
  final String? backupPath;
  final String? error;
  const WipeDatabaseResult(this.ok, {this.backupPath, this.error});
}

/// إدارة قاعدة البيانات من داخل البرنامج (للمالك/الأدمن فقط — فحص
/// الدور مسؤولية الشاشة): عرض الجداول وصفوفها بقيم حساسة مقنّعة،
/// وحذف القاعدة كلها بعد نسخة احتياطية وتأكيد مكتوب حرفيًا.
class DatabaseAdminService {
  /// النص الذي يجب كتابته حرفيًا لتأكيد الحذف — بلا قصّ مسافات
  /// وبلا أي تساهل، فأي اختلاف يرفض العملية قبل أي خطوة.
  static const String wipeConfirmText = 'حذف قاعدة البيانات';

  /// ما يظهر بدل أي قيمة حساسة.
  static const String maskedValue = '••••';

  /// أجزاء أسماء الأعمدة التي تُقنّع قيمها دائمًا. الأربعة الأولى
  /// هي المطلوبة صراحة (password تغطي password_hash وpassword_marker)،
  /// وhash/secret/token زيادة دفاعية لأي عمود حساس مستقبلي.
  static const List<String> _sensitiveColumnParts = [
    'password',
    'pin_hash',
    'code_hash',
    'ciphertext',
    'salt',
    'hash',
    'secret',
    'token',
  ];

  static bool _isSensitiveColumn(String column) {
    final c = column.toLowerCase();
    return _sensitiveColumnParts.any(c.contains);
  }

  /// اقتباس اسم جدول جاء من sqlite_master نفسه (لا من المستخدم).
  static String _quoted(String name) => '"${name.replaceAll('"', '""')}"';

  /// كل جداول القاعدة (من sqlite_master، بلا sqlite_sequence الداخلي)
  /// مع عدد صفوف كل جدول، مرتبة بالاسم.
  static Future<List<DbTableInfo>> tables() async {
    final rows = await AppDb.db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name <> 'sqlite_sequence' ORDER BY name",
    );
    final out = <DbTableInfo>[];
    for (final r in rows) {
      final name = r['name'] as String;
      final count =
          await AppDb.db.rawQuery('SELECT COUNT(*) AS c FROM ${_quoted(name)}');
      out.add(DbTableInfo(name, (count.first['c'] as num).toInt()));
    }
    return out;
  }

  /// أعمدة جدول وصفوفه (أول [limit] صفًا) مع تقنيع القيم الحساسة.
  ///
  /// الاسم يُتحقق منه ضد قائمة الجداول الفعلية قبل أي استعلام،
  /// فلا يصل أي نص غريب إلى SQL أبدًا (منع حقن) — اسم غير موجود
  /// يرمي [ArgumentError].
  static Future<DbTableData> tableRows(String name, {int limit = 200}) async {
    final known = await tables();
    DbTableInfo? info;
    for (final t in known) {
      if (t.name == name) info = t;
    }
    if (info == null) {
      throw ArgumentError('جدول غير موجود: $name');
    }
    final effectiveLimit = limit < 1 ? 1 : limit;

    final pragma =
        await AppDb.db.rawQuery('PRAGMA table_info(${_quoted(name)})');
    final columns = [for (final c in pragma) c['name'] as String];

    final raw = await AppDb.db.rawQuery(
      'SELECT * FROM ${_quoted(name)} LIMIT ?',
      [effectiveLimit],
    );

    final rows = <Map<String, Object?>>[
      for (final r in raw) _maskRow(name, r),
    ];

    return DbTableData(
      name: name,
      columns: columns,
      rows: rows,
      totalRows: info.rowCount,
      limit: effectiveLimit,
    );
  }

  /// تقنيع صف واحد: أي عمود حساس الاسم قيمته غير الفارغة تُستبدل
  /// بـ«••••». القيم الفارغة/‏null تبقى كما هي (لا شيء يُخفى فيها).
  ///
  /// حالة خاصة: جدول settings قيمه في عمود value والمفتاح في key،
  /// فمفتاح مثل admin_hash/admin_salt يُقنّع قيمته رغم أن اسم
  /// العمود نفسه بريء — وإلا تسرّبت بصمة مفتاح الإعدادات للعرض.
  static Map<String, Object?> _maskRow(String table, Map<String, Object?> row) {
    final settingsKey = table == 'settings' ? row['key'] : null;
    final maskSettingsValue =
        settingsKey is String && _isSensitiveColumn(settingsKey);
    return {
      for (final e in row.entries)
        e.key: (_isSensitiveColumn(e.key) ||
                    (maskSettingsValue && e.key == 'value')) &&
                e.value != null &&
                e.value.toString().isNotEmpty
            ? maskedValue
            : e.value,
    };
  }

  /// حذف قاعدة البيانات كلها وإعادة إنشائها فارغة بنفس المسار،
  /// فيرجع البرنامج للإعداد الأول.
  ///
  /// الترتيب إلزامي ولا يُتخطى: (1) النص المكتوب يطابق
  /// [wipeConfirmText] حرفيًا وإلا رفض قبل أي شيء، (2) نسخة
  /// احتياطية يدوية عبر [BackupService.create] — فشلها أو غياب
  /// ملفها يوقف العملية والقاعدة كما هي، (3) إغلاق القاعدة ومسح
  /// ملفها و-wal و-shm، (4) فتح جديد بنفس المسار (ينشئ المخطط
  /// الفارغ) و[Settings.load].
  ///
  /// [backupOverride] للتيستات فقط (BackupService يعتمد على
  /// path_provider) — في البرنامج الحقيقي يُترك فارغًا دائمًا.
  static Future<WipeDatabaseResult> wipeDatabase({
    required String typedConfirm,
    Future<BackupResult> Function()? backupOverride,
  }) async {
    if (typedConfirm != wipeConfirmText) {
      await Diag.warn(
          'database', 'رُفض حذف قاعدة البيانات: نص التأكيد غير مطابق');
      return const WipeDatabaseResult(false,
          error: 'نص التأكيد غير مطابق — لم يُحذف شيء.');
    }

    // (2) النسخة الاحتياطية أولًا — أي فشل هنا يوقف كل شيء.
    final BackupResult backup;
    try {
      backup = backupOverride != null
          ? await backupOverride()
          : await BackupService.create(manual: true);
    } catch (e) {
      await Diag.error(
          'database', 'توقف حذف قاعدة البيانات: فشلت النسخة الاحتياطية');
      return WipeDatabaseResult(false,
          error: 'فشلت النسخة الاحتياطية فتوقف الحذف ولم يُمسّ شيء: $e');
    }
    final backupPath = backup.path;
    if (!backup.ok || backupPath == null || backupPath.isEmpty) {
      await Diag.error(
          'database', 'توقف حذف قاعدة البيانات: فشلت النسخة الاحتياطية');
      return WipeDatabaseResult(false,
          error:
              'فشلت النسخة الاحتياطية فتوقف الحذف ولم يُمسّ شيء${backup.error == null ? '.' : ': ${backup.error}'}');
    }
    final backupFile = File(backupPath);
    if (!backupFile.existsSync() || backupFile.lengthSync() == 0) {
      await Diag.error('database',
          'توقف حذف قاعدة البيانات: ملف النسخة الاحتياطية غير موجود');
      return const WipeDatabaseResult(false,
          error:
              'ملف النسخة الاحتياطية غير موجود أو فارغ فتوقف الحذف ولم يُمسّ شيء.');
    }

    // (3)+(4) إغلاق ومسح وفتح جديد بنفس المسار.
    final dbPath = AppDb.path;
    var reopened = false;
    try {
      await AppDb.close();
      for (final suffix in ['', '-wal', '-shm']) {
        final f = File('$dbPath$suffix');
        if (f.existsSync()) f.deleteSync();
      }
      await AppDb.open(dbPath);
      reopened = true;
      await Settings.load();
    } catch (e) {
      // محاولة إنقاذ: إعادة الفتح على ما تبقى (الملف القديم إن لم
      // يُمسح، أو مخطط فارغ إن مُسح) حتى لا يبقى البرنامج بلا قاعدة.
      if (!reopened) {
        try {
          await AppDb.open(dbPath);
          await Settings.load();
        } catch (_) {}
      }
      await Diag.error(
          'database', 'فشل حذف قاعدة البيانات بعد أخذ النسخة الاحتياطية');
      return WipeDatabaseResult(false,
          backupPath: backupPath,
          error:
              'تعذّر إتمام الحذف: $e — النسخة الاحتياطية محفوظة في: $backupPath');
    }

    // السجل في القاعدة الجديدة (القديمة مُسحت بسجلاتها) — اسم ملف
    // النسخة فقط، بلا أي بيانات حساسة.
    await Diag.info('database',
        'حُذفت قاعدة البيانات وأُعيد إنشاؤها فارغة بعد نسخة احتياطية (${p.basename(backupPath)})');
    return WipeDatabaseResult(true, backupPath: backupPath);
  }
}
