import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// خطوة ترقية واحدة لقاعدة البيانات.
class Migration {
  const Migration({
    required this.version,
    required this.statements,
    this.description = '',
  });

  final int version;
  final List<String> statements;
  final String description;
}

/// يحوّل عمودًا بالجنيه إلى أقروش بتقريب لفوق.
/// يبقى NULL كما هو، لأن `CAST(NULL AS INTEGER)` = NULL.
String _piasters(String column) =>
    'CAST(CAST($column * 100 AS INTEGER) + CASE WHEN ($column * 100) > '
    'CAST($column * 100 AS INTEGER) THEN 1 ELSE 0 END AS INTEGER)';

/// المسار الأساسي للإصدار الأول — الأعمدة المالية REAL بالجنيه المصري.
const List<String> _schemaV1 = <String>[
  '''
CREATE TABLE IF NOT EXISTS app_meta (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL DEFAULT '',
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL,
  must_change_password INTEGER NOT NULL DEFAULT 1,
  is_active INTEGER NOT NULL DEFAULT 1,
  failed_attempts INTEGER NOT NULL DEFAULT 0,
  locked_until TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  last_login_at TEXT
)''',
  'CREATE INDEX IF NOT EXISTS idx_users_username ON users(username)',
  '''
CREATE TABLE IF NOT EXISTS admin_credentials (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  password_hash TEXT NOT NULL,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS partitions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  device_type TEXT NOT NULL DEFAULT 'PS4',
  device_model TEXT,
  hourly_rate REAL,
  room_class TEXT NOT NULL DEFAULT 'standard',
  status TEXT NOT NULL DEFAULT 'available',
  notes TEXT,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  sale_price REAL NOT NULL,
  purchase_price REAL,
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS sessions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  partition_id INTEGER NOT NULL REFERENCES partitions(id),
  employee_id INTEGER REFERENCES users(id),
  session_type TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'running',
  started_at TEXT NOT NULL,
  ended_at TEXT,
  paused_at TEXT,
  paused_seconds INTEGER NOT NULL DEFAULT 0,
  fixed_minutes INTEGER,
  fixed_amount REAL,
  rate_snapshot REAL NOT NULL,
  rounding_snapshot TEXT NOT NULL,
  min_minutes_snapshot INTEGER NOT NULL DEFAULT 0,
  min_amount_snapshot REAL NOT NULL DEFAULT 0,
  play_amount REAL NOT NULL DEFAULT 0,
  extras_amount REAL NOT NULL DEFAULT 0,
  discount_amount REAL NOT NULL DEFAULT 0,
  total_amount REAL NOT NULL DEFAULT 0,
  players_count INTEGER NOT NULL DEFAULT 1,
  invoice_id INTEGER,
  customer_name TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  'CREATE INDEX IF NOT EXISTS idx_sessions_partition ON sessions(partition_id)',
  'CREATE INDEX IF NOT EXISTS idx_sessions_status ON sessions(status)',
  '''
CREATE TABLE IF NOT EXISTS order_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_id INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  product_id INTEGER REFERENCES products(id),
  product_name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT '',
  unit_price REAL NOT NULL,
  quantity INTEGER NOT NULL DEFAULT 1,
  line_total REAL NOT NULL,
  created_at TEXT NOT NULL
)''',
  'CREATE INDEX IF NOT EXISTS idx_order_items_session ON order_items(session_id)',
  '''
CREATE TABLE IF NOT EXISTS invoices (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  invoice_number TEXT NOT NULL UNIQUE,
  session_id INTEGER REFERENCES sessions(id),
  employee_id INTEGER REFERENCES users(id),
  play_amount REAL NOT NULL DEFAULT 0,
  extras_amount REAL NOT NULL DEFAULT 0,
  additional_amount REAL NOT NULL DEFAULT 0,
  discount_amount REAL NOT NULL DEFAULT 0,
  total_amount REAL NOT NULL DEFAULT 0,
  payment_method TEXT NOT NULL DEFAULT 'cash',
  cash_amount REAL NOT NULL DEFAULT 0,
  electronic_amount REAL NOT NULL DEFAULT 0,
  discount_reason TEXT,
  customer_name TEXT,
  created_at TEXT NOT NULL
)''',
  'CREATE INDEX IF NOT EXISTS idx_invoices_created ON invoices(created_at)',
  '''
CREATE TABLE IF NOT EXISTS audit_log (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  action TEXT NOT NULL,
  entity_type TEXT,
  entity_id INTEGER,
  actor TEXT NOT NULL,
  details TEXT,
  created_at TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS diagnostics_log (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  level TEXT NOT NULL,
  category TEXT NOT NULL,
  message TEXT NOT NULL,
  details TEXT,
  created_at TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS pricing_config (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  base_hourly_rate REAL NOT NULL DEFAULT 0,
  rounding_mode TEXT NOT NULL DEFAULT 'exact',
  min_minutes INTEGER NOT NULL DEFAULT 0,
  min_amount REAL NOT NULL DEFAULT 0,
  vip_multiplier REAL NOT NULL DEFAULT 1.5,
  group_play_mode TEXT NOT NULL DEFAULT 'none',
  group_play_amount REAL NOT NULL DEFAULT 0,
  group_play_percent REAL NOT NULL DEFAULT 0,
  group_play_hourly_rate REAL NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL
)''',
];

/// الإصدار الثاني: المبالغ كلها أقروش (INTEGER) + أعمدة الحذف الناعم.
///
/// إعادة بناء الجداول تتم بترتيب: الجدول الأب أولًا ثم أبناؤه،
/// مع `defer_foreign_keys` حتى تُفحص المفاتيح الأجنبية مرة واحدة في نهاية العملية.
final List<String> _schemaV2 = <String>[
  // إعادة التسمية لا تلمس مراجع المفاتيح الأجنبية، والتأجيل يجعل الحذف
  // والإسقاط مؤقتين حتى يعود الجدول بنفس الاسم.
  'PRAGMA legacy_alter_table = ON',
  'PRAGMA defer_foreign_keys = ON',

  // --- قواعد التسعير ---
  'ALTER TABLE pricing_config RENAME TO pricing_config_old',
  '''
CREATE TABLE pricing_config (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  base_hourly_rate INTEGER NOT NULL DEFAULT 0,
  rounding_mode TEXT NOT NULL DEFAULT 'exact',
  min_minutes INTEGER NOT NULL DEFAULT 0,
  min_amount INTEGER NOT NULL DEFAULT 0,
  vip_multiplier REAL NOT NULL DEFAULT 1.5,
  group_play_mode TEXT NOT NULL DEFAULT 'none',
  group_play_amount INTEGER NOT NULL DEFAULT 0,
  group_play_percent REAL NOT NULL DEFAULT 0,
  group_play_hourly_rate INTEGER NOT NULL DEFAULT 0,
  updated_at TEXT NOT NULL
)''',
  'INSERT INTO pricing_config (id, base_hourly_rate, rounding_mode, min_minutes, '
      'min_amount, vip_multiplier, group_play_mode, group_play_amount, '
      'group_play_percent, group_play_hourly_rate, updated_at) '
      'SELECT id, ${_piasters('base_hourly_rate')}, rounding_mode, min_minutes, '
      '${_piasters('min_amount')}, vip_multiplier, group_play_mode, '
      '${_piasters('group_play_amount')}, group_play_percent, '
      '${_piasters('group_play_hourly_rate')}, updated_at FROM pricing_config_old',
  'DROP TABLE pricing_config_old',

  // --- الوحدات ---
  'ALTER TABLE partitions RENAME TO partitions_old',
  '''
CREATE TABLE partitions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  device_type TEXT NOT NULL DEFAULT 'PS4',
  device_model TEXT,
  hourly_rate INTEGER,
  room_class TEXT NOT NULL DEFAULT 'standard',
  status TEXT NOT NULL DEFAULT 'available',
  notes TEXT,
  archived INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  'INSERT INTO partitions (id, name, device_type, device_model, hourly_rate, '
      'room_class, status, notes, archived, created_at, updated_at) '
      'SELECT id, name, device_type, device_model, ${_piasters('hourly_rate')}, '
      'room_class, status, notes, archived, created_at, updated_at '
      'FROM partitions_old',
  'DROP TABLE partitions_old',

  // --- المنتجات: مع أعمدة الحذف الناعم ---
  'ALTER TABLE products RENAME TO products_old',
  '''
CREATE TABLE products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  sale_price INTEGER NOT NULL,
  purchase_price INTEGER,
  is_active INTEGER NOT NULL DEFAULT 1,
  is_removed INTEGER NOT NULL DEFAULT 0,
  removed_reason TEXT,
  removed_at TEXT,
  removed_by TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  'INSERT INTO products (id, name, category, sale_price, purchase_price, '
      'is_active, is_removed, removed_reason, removed_at, removed_by, '
      'created_at, updated_at) '
      'SELECT id, name, category, ${_piasters('sale_price')}, '
      '${_piasters('purchase_price')}, is_active, 0, NULL, NULL, NULL, '
      'created_at, updated_at FROM products_old',
  'DROP TABLE products_old',

  // --- الجلسات ---
  'ALTER TABLE sessions RENAME TO sessions_old',
  '''
CREATE TABLE sessions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  partition_id INTEGER NOT NULL REFERENCES partitions(id),
  employee_id INTEGER REFERENCES users(id),
  session_type TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'running',
  started_at TEXT NOT NULL,
  ended_at TEXT,
  paused_at TEXT,
  paused_seconds INTEGER NOT NULL DEFAULT 0,
  fixed_minutes INTEGER,
  fixed_amount INTEGER,
  rate_snapshot INTEGER NOT NULL,
  rounding_snapshot TEXT NOT NULL,
  min_minutes_snapshot INTEGER NOT NULL DEFAULT 0,
  min_amount_snapshot INTEGER NOT NULL DEFAULT 0,
  play_amount INTEGER NOT NULL DEFAULT 0,
  extras_amount INTEGER NOT NULL DEFAULT 0,
  discount_amount INTEGER NOT NULL DEFAULT 0,
  total_amount INTEGER NOT NULL DEFAULT 0,
  players_count INTEGER NOT NULL DEFAULT 1,
  invoice_id INTEGER,
  customer_name TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  'INSERT INTO sessions (id, partition_id, employee_id, session_type, status, '
      'started_at, ended_at, paused_at, paused_seconds, fixed_minutes, '
      'fixed_amount, rate_snapshot, rounding_snapshot, min_minutes_snapshot, '
      'min_amount_snapshot, play_amount, extras_amount, discount_amount, '
      'total_amount, players_count, invoice_id, customer_name, created_at, '
      'updated_at) '
      'SELECT id, partition_id, employee_id, session_type, status, started_at, '
      'ended_at, paused_at, paused_seconds, fixed_minutes, '
      '${_piasters('fixed_amount')}, ${_piasters('rate_snapshot')}, '
      'rounding_snapshot, min_minutes_snapshot, '
      '${_piasters('min_amount_snapshot')}, ${_piasters('play_amount')}, '
      '${_piasters('extras_amount')}, ${_piasters('discount_amount')}, '
      '${_piasters('total_amount')}, players_count, invoice_id, customer_name, '
      'created_at, updated_at FROM sessions_old',
  'DROP TABLE sessions_old',

  // --- سطور الطلبات: مع أعمدة الحذف الناعم ---
  'ALTER TABLE order_items RENAME TO order_items_old',
  '''
CREATE TABLE order_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  session_id INTEGER NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
  product_id INTEGER REFERENCES products(id),
  product_name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT '',
  unit_price INTEGER NOT NULL,
  quantity INTEGER NOT NULL DEFAULT 1,
  line_total INTEGER NOT NULL,
  is_removed INTEGER NOT NULL DEFAULT 0,
  removed_reason TEXT,
  created_at TEXT NOT NULL
)''',
  'INSERT INTO order_items (id, session_id, product_id, product_name, category, '
      'unit_price, quantity, line_total, is_removed, removed_reason, created_at) '
      'SELECT id, session_id, product_id, product_name, category, '
      '${_piasters('unit_price')}, quantity, ${_piasters('line_total')}, 0, '
      'NULL, created_at FROM order_items_old',
  'DROP TABLE order_items_old',

  // --- الفواتير ---
  'ALTER TABLE invoices RENAME TO invoices_old',
  '''
CREATE TABLE invoices (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  invoice_number TEXT NOT NULL UNIQUE,
  session_id INTEGER REFERENCES sessions(id),
  employee_id INTEGER REFERENCES users(id),
  play_amount INTEGER NOT NULL DEFAULT 0,
  extras_amount INTEGER NOT NULL DEFAULT 0,
  additional_amount INTEGER NOT NULL DEFAULT 0,
  discount_amount INTEGER NOT NULL DEFAULT 0,
  total_amount INTEGER NOT NULL DEFAULT 0,
  payment_method TEXT NOT NULL DEFAULT 'cash',
  cash_amount INTEGER NOT NULL DEFAULT 0,
  electronic_amount INTEGER NOT NULL DEFAULT 0,
  discount_reason TEXT,
  customer_name TEXT,
  created_at TEXT NOT NULL
)''',
  'INSERT INTO invoices (id, invoice_number, session_id, employee_id, '
      'play_amount, extras_amount, additional_amount, discount_amount, '
      'total_amount, payment_method, cash_amount, electronic_amount, '
      'discount_reason, customer_name, created_at) '
      'SELECT id, invoice_number, session_id, employee_id, '
      '${_piasters('play_amount')}, ${_piasters('extras_amount')}, '
      '${_piasters('additional_amount')}, ${_piasters('discount_amount')}, '
      '${_piasters('total_amount')}, payment_method, '
      '${_piasters('cash_amount')}, ${_piasters('electronic_amount')}, '
      'discount_reason, customer_name, created_at FROM invoices_old',
  'DROP TABLE invoices_old',

  // --- الفهارس من جديد بعد إعادة البناء ---
  'CREATE INDEX IF NOT EXISTS idx_sessions_partition ON sessions(partition_id)',
  'CREATE INDEX IF NOT EXISTS idx_sessions_status ON sessions(status)',
  'CREATE INDEX IF NOT EXISTS idx_order_items_session ON order_items(session_id)',
  'CREATE INDEX IF NOT EXISTS idx_invoices_created ON invoices(created_at)',
  'CREATE INDEX IF NOT EXISTS idx_products_removed ON products(is_removed)',

  'PRAGMA legacy_alter_table = OFF',
];

/// الإصدار الثالث: رقم موظف (PIN) للدخول السريع + جداول البطولات.
final List<String> _schemaV3 = <String>[
  'ALTER TABLE users ADD COLUMN pin_hash TEXT',
  '''
CREATE TABLE IF NOT EXISTS tournaments (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  game TEXT NOT NULL,
  entry_fee INTEGER NOT NULL DEFAULT 0,
  max_participants INTEGER NOT NULL DEFAULT 16,
  start_at TEXT,
  status TEXT NOT NULL DEFAULT 'upcoming',
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS tournament_participants (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  tournament_id INTEGER NOT NULL REFERENCES tournaments(id) ON DELETE CASCADE,
  player_name TEXT NOT NULL,
  paid INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL
)''',
  'CREATE INDEX IF NOT EXISTS idx_tournament_participants_tournament '
      'ON tournament_participants(tournament_id)',
];

/// مسار الترحيل: كل إصدار جديد يضيف ما ينقصه دون المساس بالبيانات الموجودة.
final List<Migration> appMigrations = <Migration>[
  const Migration(
    version: 1,
    description:
        'المخطط الأساسي: المستخدمون، الأدمن، الـ Partitions، المنتجات، الجلسات، الطلبات، الفواتير، السجلان، الإعدادات.',
    statements: _schemaV1,
  ),
  Migration(
    version: 2,
    description:
        'تحويل كل المبالغ إلى أقروش (INTEGER) بدل الجنيه العشري، وإضافة أعمدة الحذف الناعم للمنتجات وسطور الطلبات.',
    statements: _schemaV2,
  ),
  Migration(
    version: 3,
    description:
        'رقم موظف (PIN) مشفّر للدخول السريع + جداول البطولات والمشاركين.',
    statements: _schemaV3,
  ),
  const Migration(
    version: 4,
    description:
        'صفحة الحساب والتدقيق: صورة المستخدم، معرّف الفاعل وقبل/بعد في سجل التدقيق مع منع التعديل/الحذف بمشغّلات، ومن أضاف/حذف سطور الطلبات.',
    statements: _schemaV4,
  ),
  const Migration(
    version: 5,
    description:
        'المبلغ المقدَّم نقدًا في الفاتورة (tendered) لحساب الباقي للعميل.',
    statements: _schemaV5,
  ),
  const Migration(
    version: 6,
    description:
        'مدة الفاتورة المحفوظة + سعر ساعة اللعب الجماعي + التقريب بالدقيقة/النص ساعة/الساعة.',
    statements: _schemaV6,
  ),
  const Migration(
    version: 7,
    description:
        'أكواد الاستعادة وبوابة أدوات المطور: جدول security_codes — '
        'بصمات Argon2id فقط، بلا نصوص صريحة.',
    statements: _schemaV7,
  ),
  const Migration(
    version: 8,
    description:
        'برنامج الولاء: جدول customers (الجوال مفتاح فريد، الزيارات، '
        'إجمالي الخصومات) + جوال العميل على الجلسات والفواتير + '
        'خصم الولاء على الفاتورة.',
    statements: _schemaV8,
  ),
  const Migration(
    version: 9,
    description:
        'الوقت الإضافي للجلسة الثابتة على الفاتورة: الدقائق الإضافية '
        'والمبلغ وهل حُصّل أم أُعفي.',
    statements: _schemaV9,
  ),
];

/// ترحيل v4 — إضافي فقط، لا يمسّ أي بيانات موجودة.
/// الصفوف القديمة في سجل التدقيق تبقى actor_user_id = NULL.
const List<String> _schemaV4 = <String>[
  'ALTER TABLE users ADD COLUMN photo_path TEXT',
  'ALTER TABLE audit_log ADD COLUMN actor_user_id INTEGER REFERENCES users(id)',
  'ALTER TABLE audit_log ADD COLUMN before_json TEXT',
  'ALTER TABLE audit_log ADD COLUMN after_json TEXT',
  'CREATE INDEX IF NOT EXISTS idx_audit_log_actor_created '
      'ON audit_log(actor_user_id, created_at)',
  'ALTER TABLE order_items ADD COLUMN added_by_user_id INTEGER REFERENCES users(id)',
  'ALTER TABLE order_items ADD COLUMN removed_by_user_id INTEGER REFERENCES users(id)',
  '''CREATE TRIGGER trg_audit_log_no_update BEFORE UPDATE ON audit_log
  BEGIN SELECT RAISE(ABORT, 'audit_log is append-only'); END''',
  '''CREATE TRIGGER trg_audit_log_no_delete BEFORE DELETE ON audit_log
  BEGIN SELECT RAISE(ABORT, 'audit_log is append-only'); END''',
];

/// ترحيل v5 — إضافي فقط: عمود المبلغ المقدَّم نقدًا في الفواتير.
/// NULL للفواتير القديمة والدفع الإلكتروني/المختلط الدقيق.
const List<String> _schemaV5 = <String>[
  'ALTER TABLE invoices ADD COLUMN tendered_amount INTEGER',
];

/// ترحيل v6 — إضافي فقط، بلا حذف:
/// - `duration_minutes` في الفواتير (NULL للفواتير القديمة — تُشتق من الجلسة).
/// - `multi_hourly_rate` في قواعد التسعير — يبدأ مساويًا للسعر الفردي
///   حتى لا يتغيّر سعر أي محل بعد الترقية.
/// - قيم التقريب القديمة (`exact`/`nearest5`/`nearest15`) تصبح `perMinute`.
const List<String> _schemaV6 = <String>[
  'ALTER TABLE invoices ADD COLUMN duration_minutes INTEGER',
  'ALTER TABLE pricing_config ADD COLUMN multi_hourly_rate INTEGER NOT NULL DEFAULT 0',
  'UPDATE pricing_config SET multi_hourly_rate = base_hourly_rate',
  "UPDATE pricing_config SET rounding_mode = 'perMinute' WHERE rounding_mode IN ('exact', 'nearest5', 'nearest15')",
];

/// ترحيل v7 — إضافي فقط: جدول واحد لأكواد الأمان.
///
/// الصفوف (kind مفتاح أساسي):
/// - `variable_recovery`: بصمة Argon2id للكود المتغيّر — يُستخدم مرة
///   واحدة ثم يُستبدل بكود جديد فور نجاح الاستعادة.
/// - `main_recovery`: بصمة Argon2id للكود الرئيسي — يكتبه المالك مرة
///   عند الإعداد، ويبقى صالحًا بعد كل استخدام.
/// - `recovery_lockout`: حالة القفل المشتركة لمحاولات الاستعادة (5
///   محاولات فاشلة تقفل 15 دقيقة) — code_hash يبقى NULL هنا.
/// - `dev_invite`: حالة القفل نفسها لبوابة أدوات المطور — code_hash
///   يبقى NULL هنا، لأن بصمة كود الدعوة ثابتة في المصدر (RecoveryService)
///   ولا تُخزَّن في قاعدة البيانات أبدًا.
///
/// لا يُخزَّن أي كود كنص صريح في أي مكان — البصمات فقط.
const List<String> _schemaV7 = <String>[
  '''
CREATE TABLE IF NOT EXISTS security_codes (
  kind TEXT PRIMARY KEY,
  code_hash TEXT,
  failed_attempts INTEGER NOT NULL DEFAULT 0,
  locked_until TEXT,
  updated_at TEXT NOT NULL
)''',
];

/// ترحيل v8 — إضافي فقط: برنامج الولاء.
///
/// - جدول `customers`: عميل واحد لكل جوال (UNIQUE)؛ الزيارات تزيد
///   مع كل جلسة للعميل، وإجمالي الخصومات يتراكم من فواتير الولاء.
/// - `customer_mobile` على الجلسات والفواتير — يربط الجلسة بعميلها.
/// - `loyalty_discount_piasters` على الفواتير — خصم الولاء وحده،
///   منفصل عن الخصم اليدوي في `discount_amount`.
const List<String> _schemaV8 = <String>[
  '''
CREATE TABLE IF NOT EXISTS customers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL DEFAULT '',
  mobile TEXT NOT NULL UNIQUE,
  visits INTEGER NOT NULL DEFAULT 0,
  total_discount_piasters INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
)''',
  'CREATE INDEX IF NOT EXISTS idx_customers_mobile ON customers(mobile)',
  'ALTER TABLE sessions ADD COLUMN customer_mobile TEXT',
  'ALTER TABLE invoices ADD COLUMN customer_mobile TEXT',
  'ALTER TABLE invoices ADD COLUMN loyalty_discount_piasters INTEGER NOT NULL DEFAULT 0',
];

/// ترحيل v9 — إضافي فقط: الوقت الإضافي للجلسة الثابتة على الفاتورة.
/// `overtime_charged` = 1 عند التحصيل، 0 عند الإعفاء؛ لا معنى له
/// حين يكون الوقت الإضافي صفرًا.
const List<String> _schemaV9 = <String>[
  'ALTER TABLE invoices ADD COLUMN overtime_minutes INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE invoices ADD COLUMN overtime_amount_piasters INTEGER NOT NULL DEFAULT 0',
  'ALTER TABLE invoices ADD COLUMN overtime_charged INTEGER NOT NULL DEFAULT 0',
];

/// أحدث إصدار من مخطط قاعدة البيانات.
int get currentSchemaVersion =>
    appMigrations.isEmpty ? 0 : appMigrations.last.version;

/// تطبيق الترحيلات من `fromVersion` إلى `toVersion` بالترتيب.
Future<void> applyMigrations(
  DatabaseExecutor database,
  int fromVersion,
  int toVersion, {
  void Function(Migration migration, String statement)? onStatement,
  List<Migration>? migrations,
}) async {
  final steps = migrations ?? appMigrations;
  for (final migration in steps) {
    if (migration.version <= fromVersion || migration.version > toVersion) {
      continue;
    }
    for (final statement in migration.statements) {
      await database.execute(statement);
      onStatement?.call(migration, statement);
    }
  }
}
