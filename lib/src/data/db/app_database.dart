import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../services/diagnostics_service.dart';
import 'sqlite_initializer.dart';
import 'migrations.dart';

/// قاعدة البيانات المحلية — ملف SQLite واحد على جهاز المحل (SRS 13).
class AppDatabase {
  AppDatabase._(this._database, this.filePath);

  Database? _database;

  /// مسار ملف قاعدة البيانات على القرص.
  final String filePath;

  Database get database {
    final db = _database;
    if (db == null) {
      throw StateError('قاعدة البيانات مغلقة حاليًا');
    }
    return db;
  }

  bool get isOpen => _database != null;

  /// يفتح ملف قاعدة البيانات ويطبّق مسار الترحيل.
  static Future<AppDatabase> open({
    required String filePath,
    DiagnosticsService? diagnostics,
  }) async {
    SqliteInitializer.initialize();
    final db = await _openConnection(filePath);
    final appDatabase = AppDatabase._(db, filePath);
    diagnostics?.attach(appDatabase);
    return appDatabase;
  }

  /// قاعدة في الذاكرة — تُستخدم في الاختبارات فقط.
  static Future<AppDatabase> openInMemory({
    DiagnosticsService? diagnostics,
  }) async {
    SqliteInitializer.initialize();
    final db = await _openConnection(inMemoryDatabasePath);
    final appDatabase = AppDatabase._(db, inMemoryDatabasePath);
    diagnostics?.attach(appDatabase);
    return appDatabase;
  }

  /// يفتح الاتصال ويطبّق كل الترحيلات المتبقية.
  static Future<Database> _openConnection(String path) async {
    final db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        onConfigure: (Database db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
      ),
    );
    await applyPendingMigrations(db);
    return db;
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    await db?.close();
  }

  /// إعادة فتح قاعدة البيانات بعد استعادة نسخة احتياطية.
  Future<void> reopen() async {
    await close();
    _database = await _openConnection(filePath);
  }

  /// يطبّق الترحيلات المتبقية على قاعدة مفتوحة.
  ///
  /// إعادة بناء الجداول — مثل تحويل المبالغ إلى أقروش — تتطلب إيقاف المفاتيح
  /// الأجنبية أثناء العملية، و `PRAGMA foreign_keys` لا يعمل داخل معاملة.
  /// لذلك يُنفَّذ الترحيل هنا خارج معاملة sqflite، ولكل إصدار معاملة
  /// صريحة: إما تكتمل كلها أو لا يتغيّر شيء.
  static Future<void> applyPendingMigrations(Database db) async {
    final rows = await db.rawQuery('PRAGMA user_version');
    final current = (rows.first.values.first as int?) ?? 0;
    if (current >= currentSchemaVersion) {
      return;
    }

    await db.execute('PRAGMA foreign_keys = OFF');
    try {
      for (final migration in appMigrations) {
        if (migration.version <= current) {
          continue;
        }
        await db.transaction((Transaction txn) async {
          for (final statement in migration.statements) {
            await txn.execute(statement);
          }
        });
      }
      await db.execute('PRAGMA user_version = $currentSchemaVersion');
    } finally {
      await db.execute('PRAGMA foreign_keys = ON');
    }
  }
}
