import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// قاعدة SQLite المحلية الوحيدة — كل بيانات النظام هنا (Local-First).
class AppDb {
  static late Database db;
  static late String path;
  static const schemaVersion = 11;

  static Future<String> defaultPath() async {
    final dir = await getApplicationSupportDirectory();
    final d = Directory(p.join(dir.path, 'PlayHub'));
    if (!d.existsSync()) d.createSync(recursive: true);
    return p.join(d.path, 'playhub.db');
  }

  static Future<void> open([String? customPath]) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    path = customPath ?? await defaultPath();
    db = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (d) async {
          await d.execute('PRAGMA foreign_keys = ON');
          await d.execute('PRAGMA journal_mode = WAL');
          await d.execute('PRAGMA synchronous = NORMAL');
        },
        onCreate: (d, v) async {
          final b = d.batch();
          for (final s in _schema) {
            b.execute(s);
          }
          await b.commit(noResult: true);
        },
        // ترقية قواعد البيانات الموجودة (مثل أجهزة المحل) دون مسح أي بيانات.
        onUpgrade: (d, oldV, newV) async {
          if (oldV < 2) {
            // v1.3: الدفع بنقاط الولاء — عدد النقاط وقيمتها بالجنيه في كل فاتورة.
            await d.execute(
                "ALTER TABLE invoices ADD COLUMN points_used INTEGER NOT NULL DEFAULT 0");
            await d.execute(
                "ALTER TABLE invoices ADD COLUMN points_amount REAL NOT NULL DEFAULT 0");
          }
          if (oldV < 3) {
            // v1.3.1: أيدي التحكم الخاصة بالجلسة (JSON لقائمة الأرقام التعريفية).
            await d
                .execute('ALTER TABLE sessions ADD COLUMN controller_ids TEXT');
          }
          if (oldV < 4) {
            // v1.3.3: وقت إضافي للجلسات محددة المدة + المقدَّم والباقي في الفواتير
            // + رقم الموظف (PIN) + أكواد استعادة كلمة المرور.
            await d.execute(
                'ALTER TABLE sessions ADD COLUMN overtime_minutes INTEGER NOT NULL DEFAULT 0');
            await d.execute(
                'ALTER TABLE sessions ADD COLUMN overtime_amount REAL NOT NULL DEFAULT 0');
            await d.execute(
                'ALTER TABLE sessions ADD COLUMN overtime_charged INTEGER NOT NULL DEFAULT 1');
            await d.execute(
                'ALTER TABLE invoices ADD COLUMN overtime_minutes INTEGER NOT NULL DEFAULT 0');
            await d.execute(
                'ALTER TABLE invoices ADD COLUMN overtime_amount REAL NOT NULL DEFAULT 0');
            await d.execute(
                'ALTER TABLE invoices ADD COLUMN overtime_charged INTEGER NOT NULL DEFAULT 1');
            await d.execute('ALTER TABLE invoices ADD COLUMN tendered REAL');
            await d.execute(
                'ALTER TABLE invoices ADD COLUMN change_due REAL NOT NULL DEFAULT 0');
            await d
                .execute('ALTER TABLE invoices ADD COLUMN change_action TEXT');
            await d.execute('ALTER TABLE users ADD COLUMN pin_hash TEXT');
            await d.execute('''CREATE TABLE security_codes(
              kind TEXT PRIMARY KEY,
              code_hash TEXT,
              failed_attempts INTEGER NOT NULL DEFAULT 0,
              locked_until TEXT,
              updated_at TEXT)''');
          }
          if (oldV < 5) {
            // v1.3.4: أفاتار لكل مستخدم (مفتاح الشخصية، مثل 'char-1').
            await d.execute('ALTER TABLE users ADD COLUMN avatar TEXT');
          }
          if (oldV < 6) {
            // v1.3.5: قائمة أكواد الاستعادة المتغيّرة (الـ 15 الأحدث) —
            // بصمات Argon2id فقط؛ النص الأصلي يعيش في secret.txt فقط.
            await d.execute('''CREATE TABLE recovery_codes(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              code_hash TEXT NOT NULL UNIQUE,
              created_at TEXT NOT NULL,
              consumed INTEGER NOT NULL DEFAULT 0)''');
          }
          if (oldV < 7) {
            // v1.3.6 — الخزنة الثابتة (درج المكتب) عبر كل الورديات:
            // حركات تُسجَّل بلا وردية مفتوحة (مثل تكلفة إصلاح تُدفع بعد
            // إغلاق الوردية)، وتحذيرات عجز الافتتاح التي تبقى حتى يُقرّها
            // المالك، فتختفي نهائيًا.
            await d.execute('''CREATE TABLE safe_movements(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              kind TEXT NOT NULL,
              amount REAL NOT NULL,
              note TEXT,
              invoice_id INTEGER REFERENCES invoices(id),
              user_id INTEGER NOT NULL,
              applied_shift_id INTEGER REFERENCES shifts(id),
              ts INTEGER NOT NULL)''');
            await d.execute('''CREATE TABLE safe_alerts(
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              shift_id INTEGER REFERENCES shifts(id),
              expected REAL NOT NULL,
              counted REAL NOT NULL,
              shortfall REAL NOT NULL,
              created_ts INTEGER NOT NULL,
              acknowledged INTEGER NOT NULL DEFAULT 0,
              acknowledged_at INTEGER,
              acknowledged_by INTEGER REFERENCES users(id))''');
          }
          if (oldV < 8) {
            // v1.3.7 — أرشفة العميل (حذف ناعم): عميل له سجل جلسات/فواتير/
            // رصيد يُخفى من القوائم بدل حذفه، فتبقى التقارير سليمة.
            // قواعد قديمة جدًا قد لا يكون فيها جدول العملاء أصلًا
            // (يُنشأ لاحقًا بعمود الأرشفة) — لا نكسر الترقية.
            final hasCustomers = await d.rawQuery(
                "SELECT name FROM sqlite_master WHERE type='table' AND name='customers'");
            if (hasCustomers.isNotEmpty) {
              final cols = await d.rawQuery('PRAGMA table_info(customers)');
              if (!cols.any((c) => c['name'] == 'archived')) {
                await d.execute(
                    'ALTER TABLE customers ADD COLUMN archived INTEGER NOT NULL DEFAULT 0');
              }
            }
          }
          if (oldV < 9) {
            // v1.3.7 (بند 10) — نسخة مشفرة من كلمة مرور المالك
            // بالمفتاح العام المضمّن، لاستعادتها بالمفتاح الخاص في
            // برنامج فك التشفير المنفصل. صف واحد فقط، إضافة فقط —
            // لا حذف ولا تعديل لأي بيانات موجودة.
            await d.execute('''CREATE TABLE owner_password_recovery(
              id INTEGER PRIMARY KEY CHECK(id = 1),
              ciphertext TEXT NOT NULL,
              updated_at TEXT)''');
          }
          if (oldV < 10) {
            // v1.3.7 (صفحة Developer المستقلة) — نسخة مشفرة لكل حساب أدمن
            // على حدة، مع بصمة المفتاح العام المستخدم وعلامة نسخة
            // كلمة المرور، عشان نعرف مين متغطي بالمفتاح الحالي
            // ومين لسه. إعادة بناء الجدول تنقل النسخة القديمة كما
            // هي (user_id فارغ = نسخة مفتاح الإعدادات/قبل التتبع)
            // — لا مسح ولا إعادة تشفير لأي نسخة موجودة.
            final hasTable = await d.rawQuery(
                "SELECT name FROM sqlite_master WHERE type='table' AND name='owner_password_recovery'");
            if (hasTable.isEmpty) {
              await d.execute('''CREATE TABLE owner_password_recovery(
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER UNIQUE,
                ciphertext TEXT NOT NULL,
                updated_at TEXT,
                key_fingerprint TEXT,
                password_marker TEXT)''');
            } else {
              await d.execute('''CREATE TABLE owner_password_recovery_new(
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                user_id INTEGER UNIQUE,
                ciphertext TEXT NOT NULL,
                updated_at TEXT,
                key_fingerprint TEXT,
                password_marker TEXT)''');
              await d.execute(
                  '''INSERT INTO owner_password_recovery_new(id, ciphertext, updated_at)
                SELECT id, ciphertext, updated_at FROM owner_password_recovery''');
              await d.execute('DROP TABLE owner_password_recovery');
              await d.execute(
                  'ALTER TABLE owner_password_recovery_new RENAME TO owner_password_recovery');
            }
          }
          if (oldV < 11) {
            // v1.3.7 (نظام الموظفين) — بيانات الموظف وجدوله وإجازاته
            // وحضوره وخصوماته وتنبيهات الأدمن وصلاحيات الصفحات.
            // إضافة أعمدة وجداول فقط — لا مسح لأي بيانات موجودة،
            // والحسابات القديمة تكمل بقيم افتراضية آمنة.
            // قواعد قديمة جدًا قد لا يكون فيها جدول المستخدمين أصلًا
            // في fixture/نسخة جزئية — لا نكسر الترقية.
            final ucols = await d.rawQuery('PRAGMA table_info(users)');
            if (ucols.isNotEmpty) {
              Future<void> addCol(String name, String def) async {
                if (!ucols.any((c) => c['name'] == name)) {
                  await d.execute('ALTER TABLE users ADD COLUMN $name $def');
                }
              }

              await addCol('full_name', 'TEXT');
              await addCol('salary', 'REAL NOT NULL DEFAULT 0');
              await addCol('hire_date', 'INTEGER');
              await addCol('archived', 'INTEGER NOT NULL DEFAULT 0');
              await addCol('grace_minutes', 'INTEGER NOT NULL DEFAULT 10');
              await addCol(
                  'deduction_kind', "TEXT NOT NULL DEFAULT 'per_minute'");
              await addCol('deduction_value', 'REAL NOT NULL DEFAULT 0');
              await addCol('page_perms', 'TEXT');
            }
            // أرشفة الباقة (حذف ناعم): باقة لها اشتراكات منتهية
            // تختفي من القائمة بدل حذف سجل عملائها.
            final pcols = await d.rawQuery('PRAGMA table_info(packages)');
            if (pcols.isNotEmpty &&
                !pcols.any((c) => c['name'] == 'archived')) {
              await d.execute(
                  'ALTER TABLE packages ADD COLUMN archived INTEGER NOT NULL DEFAULT 0');
            }
            for (final stmt in employeeSchema) {
              await d.execute(stmt);
            }
          }
        },
      ),
    );
  }

  static Future<void> close() async {
    try {
      await db.execute('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {}
    await db.close();
  }

  static const _schema = <String>[
    '''CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)''',
    '''CREATE TABLE users(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      username TEXT NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      salt TEXT NOT NULL,
      role TEXT NOT NULL,
      must_change INTEGER NOT NULL DEFAULT 1,
      active INTEGER NOT NULL DEFAULT 1,
      pin_hash TEXT,
      avatar TEXT,
      full_name TEXT,
      salary REAL NOT NULL DEFAULT 0,
      hire_date INTEGER,
      archived INTEGER NOT NULL DEFAULT 0,
      grace_minutes INTEGER NOT NULL DEFAULT 10,
      deduction_kind TEXT NOT NULL DEFAULT 'per_minute',
      deduction_value REAL NOT NULL DEFAULT 0,
      page_perms TEXT,
      created_at INTEGER NOT NULL)''',
    '''CREATE TABLE partitions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      device_type TEXT NOT NULL DEFAULT 'PS4',
      device_model TEXT,
      hourly_price REAL,
      room_class TEXT NOT NULL DEFAULT 'normal',
      status TEXT NOT NULL DEFAULT 'available',
      notes TEXT,
      archived INTEGER NOT NULL DEFAULT 0,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL)''',
    '''CREATE TABLE products(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      category TEXT NOT NULL,
      sale_price REAL NOT NULL,
      cost_price REAL,
      stock REAL NOT NULL DEFAULT 0,
      track_stock INTEGER NOT NULL DEFAULT 0,
      reorder_level REAL,
      sku TEXT,
      active INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL)''',
    '''CREATE TABLE customers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      balance REAL NOT NULL DEFAULT 0,
      loyalty_points INTEGER NOT NULL DEFAULT 0,
      total_minutes INTEGER NOT NULL DEFAULT 0,
      total_spent REAL NOT NULL DEFAULT 0,
      archived INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL)''',
    '''CREATE TABLE packages(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      kind TEXT NOT NULL,
      price REAL NOT NULL,
      hours REAL NOT NULL DEFAULT 0,
      credit REAL NOT NULL DEFAULT 0,
      valid_days INTEGER,
      rules TEXT,
      active INTEGER NOT NULL DEFAULT 1,
      archived INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE customer_packages(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      customer_id INTEGER NOT NULL REFERENCES customers(id),
      package_id INTEGER NOT NULL REFERENCES packages(id),
      remaining_minutes INTEGER NOT NULL DEFAULT 0,
      remaining_credit REAL NOT NULL DEFAULT 0,
      expires_at INTEGER,
      status TEXT NOT NULL DEFAULT 'active',
      created_at INTEGER NOT NULL)''',
    '''CREATE TABLE balance_tx(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      customer_id INTEGER NOT NULL REFERENCES customers(id),
      amount REAL NOT NULL,
      kind TEXT NOT NULL,
      note TEXT,
      user_id INTEGER,
      ts INTEGER NOT NULL)''',
    '''CREATE TABLE rewards(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      points_cost INTEGER NOT NULL,
      credit_value REAL NOT NULL DEFAULT 0,
      active INTEGER NOT NULL DEFAULT 1)''',
    '''CREATE TABLE shifts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER NOT NULL REFERENCES users(id),
      open_ts INTEGER NOT NULL,
      close_ts INTEGER,
      opening_balance REAL NOT NULL DEFAULT 0,
      expected REAL,
      actual REAL,
      difference REAL,
      status TEXT NOT NULL DEFAULT 'open',
      note TEXT)''',
    '''CREATE TABLE sessions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      partition_id INTEGER NOT NULL REFERENCES partitions(id),
      type TEXT NOT NULL,
      customer_id INTEGER REFERENCES customers(id),
      customer_package_id INTEGER REFERENCES customer_packages(id),
      controller_ids TEXT,
      user_id INTEGER NOT NULL REFERENCES users(id),
      shift_id INTEGER REFERENCES shifts(id),
      players INTEGER NOT NULL DEFAULT 1,
      start_ts INTEGER NOT NULL,
      end_ts INTEGER,
      paused_total_ms INTEGER NOT NULL DEFAULT 0,
      paused_at INTEGER,
      planned_minutes INTEGER,
      hourly_snapshot REAL NOT NULL,
      policy_snapshot TEXT NOT NULL,
      play_amount REAL,
      billed_minutes INTEGER,
      package_minutes_used INTEGER NOT NULL DEFAULT 0,
      overtime_minutes INTEGER NOT NULL DEFAULT 0,
      overtime_amount REAL NOT NULL DEFAULT 0,
      overtime_charged INTEGER NOT NULL DEFAULT 1,
      status TEXT NOT NULL DEFAULT 'active',
      alerted INTEGER NOT NULL DEFAULT 0)''',
    // جلسة واحدة غير مسوّاة لكل Partition
    '''CREATE UNIQUE INDEX one_open_session ON sessions(partition_id) WHERE status IN ('active','paused','ended')''',
    '''CREATE TABLE session_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      session_id INTEGER NOT NULL REFERENCES sessions(id),
      product_id INTEGER REFERENCES products(id),
      name TEXT NOT NULL,
      price REAL NOT NULL,
      qty REAL NOT NULL,
      ts INTEGER NOT NULL)''',
    '''CREATE TABLE invoices(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      session_id INTEGER REFERENCES sessions(id),
      customer_id INTEGER REFERENCES customers(id),
      user_id INTEGER NOT NULL REFERENCES users(id),
      shift_id INTEGER REFERENCES shifts(id),
      play_amount REAL NOT NULL DEFAULT 0,
      items_amount REAL NOT NULL DEFAULT 0,
      discount REAL NOT NULL DEFAULT 0,
      discount_reason TEXT,
      total REAL NOT NULL,
      method TEXT NOT NULL,
      cash_amount REAL NOT NULL DEFAULT 0,
      electronic_amount REAL NOT NULL DEFAULT 0,
      balance_amount REAL NOT NULL DEFAULT 0,
      points_used INTEGER NOT NULL DEFAULT 0,
      points_amount REAL NOT NULL DEFAULT 0,
      overtime_minutes INTEGER NOT NULL DEFAULT 0,
      overtime_amount REAL NOT NULL DEFAULT 0,
      overtime_charged INTEGER NOT NULL DEFAULT 1,
      tendered REAL,
      change_due REAL NOT NULL DEFAULT 0,
      change_action TEXT,
      refunded REAL NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL)''',
    '''CREATE TABLE cash_movements(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      shift_id INTEGER NOT NULL REFERENCES shifts(id),
      kind TEXT NOT NULL,
      amount REAL NOT NULL,
      note TEXT,
      invoice_id INTEGER REFERENCES invoices(id),
      user_id INTEGER NOT NULL,
      ts INTEGER NOT NULL)''',
    '''CREATE TABLE stock_moves(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL REFERENCES products(id),
      kind TEXT NOT NULL,
      qty REAL NOT NULL,
      reason TEXT,
      user_id INTEGER,
      ts INTEGER NOT NULL)''',
    '''CREATE TABLE controllers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT NOT NULL,
      partition_id INTEGER REFERENCES partitions(id),
      status TEXT NOT NULL DEFAULT 'ok',
      notes TEXT)''',
    '''CREATE TABLE maintenance(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      partition_id INTEGER REFERENCES partitions(id),
      controller_id INTEGER REFERENCES controllers(id),
      kind TEXT NOT NULL,
      description TEXT,
      cost REAL NOT NULL DEFAULT 0,
      technician TEXT,
      status TEXT NOT NULL DEFAULT 'open',
      opened_at INTEGER NOT NULL,
      closed_at INTEGER)''',
    '''CREATE TABLE tournaments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      game TEXT,
      mode TEXT NOT NULL,
      fee REAL NOT NULL DEFAULT 0,
      prize TEXT,
      status TEXT NOT NULL DEFAULT 'registration',
      winner TEXT,
      created_at INTEGER NOT NULL)''',
    '''CREATE TABLE tournament_players(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      tournament_id INTEGER NOT NULL REFERENCES tournaments(id),
      customer_id INTEGER REFERENCES customers(id),
      name TEXT NOT NULL,
      paid INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE tournament_matches(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      tournament_id INTEGER NOT NULL REFERENCES tournaments(id),
      round INTEGER NOT NULL,
      slot INTEGER NOT NULL DEFAULT 0,
      p1 INTEGER REFERENCES tournament_players(id),
      p2 INTEGER REFERENCES tournament_players(id),
      score1 INTEGER,
      score2 INTEGER,
      winner INTEGER REFERENCES tournament_players(id))''',
    '''CREATE TABLE expenses_fixed(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      monthly_amount REAL NOT NULL)''',
    '''CREATE TABLE audit_log(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ts INTEGER NOT NULL,
      username TEXT,
      action TEXT NOT NULL,
      entity TEXT,
      before TEXT,
      after TEXT)''',
    '''CREATE TABLE diag_log(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ts INTEGER NOT NULL,
      level TEXT NOT NULL,
      area TEXT,
      message TEXT NOT NULL)''',
    '''CREATE TABLE security_codes(
      kind TEXT PRIMARY KEY,
      code_hash TEXT,
      failed_attempts INTEGER NOT NULL DEFAULT 0,
      locked_until TEXT,
      updated_at TEXT)''',
    '''CREATE TABLE recovery_codes(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code_hash TEXT NOT NULL UNIQUE,
      created_at TEXT NOT NULL,
      consumed INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE owner_password_recovery(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER UNIQUE,
      ciphertext TEXT NOT NULL,
      updated_at TEXT,
      key_fingerprint TEXT,
      password_marker TEXT)''',
    '''CREATE TABLE safe_movements(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      kind TEXT NOT NULL,
      amount REAL NOT NULL,
      note TEXT,
      invoice_id INTEGER REFERENCES invoices(id),
      user_id INTEGER NOT NULL,
      applied_shift_id INTEGER REFERENCES shifts(id),
      ts INTEGER NOT NULL)''',
    '''CREATE TABLE safe_alerts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      shift_id INTEGER REFERENCES shifts(id),
      expected REAL NOT NULL,
      counted REAL NOT NULL,
      shortfall REAL NOT NULL,
      created_ts INTEGER NOT NULL,
      acknowledged INTEGER NOT NULL DEFAULT 0,
      acknowledged_at INTEGER,
      acknowledged_by INTEGER REFERENCES users(id))''',
    '''CREATE INDEX idx_sessions_start ON sessions(start_ts)''',
    '''CREATE INDEX idx_invoices_created ON invoices(created_at)''',
    '''CREATE INDEX idx_audit_ts ON audit_log(ts)''',
    ...employeeSchema,
  ];

  /// جداول نظام الموظفين (v1.3.7) — تُنشأ مع القاعدة الجديدة
  /// وتُضاف بالترقية للقواعد الموجودة دون مسح أي بيانات.
  static const employeeSchema = <String>[
    '''CREATE TABLE IF NOT EXISTS employee_schedule(
      user_id INTEGER NOT NULL REFERENCES users(id),
      weekday INTEGER NOT NULL,
      start_min INTEGER NOT NULL,
      end_min INTEGER NOT NULL,
      PRIMARY KEY(user_id, weekday))''',
    '''CREATE TABLE IF NOT EXISTS employee_leaves(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER NOT NULL REFERENCES users(id),
      day TEXT NOT NULL,
      note TEXT,
      created_by INTEGER,
      created_at INTEGER NOT NULL,
      UNIQUE(user_id, day))''',
    '''CREATE TABLE IF NOT EXISTS attendance(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER NOT NULL REFERENCES users(id),
      day TEXT NOT NULL,
      check_in INTEGER,
      check_out INTEGER,
      late_minutes INTEGER NOT NULL DEFAULT 0,
      early_minutes INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'present',
      UNIQUE(user_id, day))''',
    '''CREATE TABLE IF NOT EXISTS deductions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      user_id INTEGER NOT NULL REFERENCES users(id),
      amount REAL NOT NULL,
      reason TEXT NOT NULL,
      kind TEXT NOT NULL DEFAULT 'manual',
      status TEXT NOT NULL DEFAULT 'approved',
      day TEXT,
      minutes INTEGER NOT NULL DEFAULT 0,
      created_by INTEGER,
      created_at INTEGER NOT NULL,
      decided_by INTEGER,
      decided_at INTEGER,
      seen_by_employee INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE IF NOT EXISTS admin_notifications(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      kind TEXT NOT NULL,
      user_id INTEGER,
      title TEXT NOT NULL,
      detail TEXT NOT NULL,
      deduction_id INTEGER REFERENCES deductions(id),
      day TEXT,
      created_at INTEGER NOT NULL,
      seen INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE INDEX IF NOT EXISTS idx_attendance_day ON attendance(day)''',
    '''CREATE INDEX IF NOT EXISTS idx_deductions_user ON deductions(user_id, status)''',
    '''CREATE INDEX IF NOT EXISTS idx_admin_notif_seen ON admin_notifications(seen, created_at)''',
  ];
}
