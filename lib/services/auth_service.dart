import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import '../core/avatars.dart';
import '../core/permissions.dart';
import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';
import 'password_service.dart';

const kMinPasswordLength = 4;
const kMinPinLength = 4;
const kMaxPinLength = 6;

class AuthUser {
  final int id;
  final String username;
  final String role;
  final bool mustChange;
  final String? avatar;
  const AuthUser(this.id, this.username, this.role, this.mustChange, [this.avatar]);

  AuthUser copyWith({bool? mustChange, String? avatar, bool clearAvatar = false}) =>
      AuthUser(id, username, role, mustChange ?? this.mustChange, clearAvatar ? null : (avatar ?? this.avatar));
}

enum LoginStatus { ok, badCredentials, inactive, noPin }

class LoginResult {
  final LoginStatus status;
  final AuthUser? user;
  const LoginResult(this.status, [this.user]);
}

class AuthService {
  static String newSalt() {
    final r = Random.secure();
    return base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  /// Hash أحادي الاتجاه: SHA-256 مع Salt وتكرار 5000 مرة.
  static String hash(String password, String salt) {
    List<int> bytes = utf8.encode('$salt:$password');
    for (var i = 0; i < 5000; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return base64Url.encode(bytes);
  }

  static bool _eq(String a, String b) {
    if (a.length != b.length) return false;
    var r = 0;
    for (var i = 0; i < a.length; i++) {
      r |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return r == 0;
  }

  /// قواعد كلمة المرور (القسم 4.2): تطابق الحقلين + حد أدنى للطول.
  static String? validateNew(String a, String b) {
    if (a.length < kMinPasswordLength) return 'كلمة المرور لا تقل عن $kMinPasswordLength أحرف';
    if (a != b) return 'الحقلان غير متطابقين';
    return null;
  }

  // ===== المستخدمون =====
  static Future<LoginResult> login(String username, String password) async {
    final rows = await AppDb.db.query('users', where: 'username = ?', whereArgs: [username.trim()], limit: 1);
    if (rows.isEmpty) return const LoginResult(LoginStatus.badCredentials);
    final u = rows.first;
    if (!_eq(hash(password, u['salt'] as String), u['password_hash'] as String)) {
      await Diag.warn('auth', 'محاولة دخول فاشلة');
      return const LoginResult(LoginStatus.badCredentials);
    }
    if ((u['active'] as int) == 0) return const LoginResult(LoginStatus.inactive);
    return LoginResult(
      LoginStatus.ok,
      AuthUser(u['id'] as int, u['username'] as String, u['role'] as String, (u['must_change'] as int) == 1, u['avatar'] as String?),
    );
  }

  // ===== الدخول برقم الموظف (PIN) — v1.3.3، القسم 4.4 =====
  /// رقم الموظف: 4–6 أرقام، يضبطه الأدمن لكل موظف، ويُحفظ بصمة Argon2id فقط.
  static String? validatePin(String pin) {
    if (pin.length < kMinPinLength || pin.length > kMaxPinLength) {
      return 'رقم الموظف من $kMinPinLength إلى $kMaxPinLength أرقام';
    }
    if (!RegExp(r'^[0-9]+$').hasMatch(pin)) return 'رقم الموظف أرقام فقط';
    return null;
  }

  static Future<LoginResult> loginWithPin(String username, String pin) async {
    final rows = await AppDb.db.query('users', where: 'username = ?', whereArgs: [username.trim()], limit: 1);
    if (rows.isEmpty) return const LoginResult(LoginStatus.badCredentials);
    final u = rows.first;
    if ((u['active'] as int) == 0) return const LoginResult(LoginStatus.inactive);
    final stored = u['pin_hash'] as String?;
    if (stored == null) return const LoginResult(LoginStatus.noPin);
    if (!await PasswordService.verify(pin, stored)) {
      await Diag.warn('auth', 'محاولة دخول برقم موظف فاشلة');
      return const LoginResult(LoginStatus.badCredentials);
    }
    return LoginResult(
      LoginStatus.ok,
      AuthUser(u['id'] as int, u['username'] as String, u['role'] as String, (u['must_change'] as int) == 1, u['avatar'] as String?),
    );
  }

  /// يضبط الأدمن رقم موظف لحساب (أو يغيّره) — يُحفظ بصمة فقط.
  static Future<void> setPin(int userId, String pin) async {
    final err = validatePin(pin);
    if (err != null) throw Exception(err);
    final hash = await PasswordService.hash(pin);
    await AppDb.db.update('users', {'pin_hash': hash}, where: 'id = ?', whereArgs: [userId]);
    await Audit.log('تعيين رقم موظف (PIN)', entity: 'user:$userId');
  }

  /// يزيل الأدمن رقم الموظف من حساب.
  static Future<void> clearPin(int userId) async {
    await AppDb.db.update('users', {'pin_hash': null}, where: 'id = ?', whereArgs: [userId]);
    await Audit.log('إزالة رقم موظف (PIN)', entity: 'user:$userId');
  }

  // ===== الأفاتار (v1.3.4) =====
  /// يختار المستخدم شخصيته من بروفايله. البوس (char-7) للأدمن فقط —
  /// يُرفض للموظفين هنا أيضًا (لا يعتمد على إخفائه في الواجهة فقط).
  static Future<void> setAvatar(int userId, String key) async {
    if (!kAvatars.containsKey(key)) throw Exception('شخصية غير معروفة');
    final rows = await AppDb.db.query('users', columns: ['role'], where: 'id = ?', whereArgs: [userId], limit: 1);
    if (rows.isEmpty) throw Exception('حساب غير موجود');
    if (key == kAvatarBossKey && rows.first['role'] != Role.admin) {
      throw Exception('شخصية المدير للأدمن فقط');
    }
    await AppDb.db.update('users', {'avatar': key}, where: 'id = ?', whereArgs: [userId]);
    await Audit.log('تغيير الأفاتار', entity: 'user:$userId', after: {'avatar': key});
  }

  // ===== الدخول بالبصمة (Windows Hello) — v1.3.4، للأدمن فقط =====
  /// هل هذا المستخدم حساب أدمن (المالك) ونشط؟ البصمة للأدمن فقط.
  static Future<bool> isAdminUser(String username) async {
    final rows = await AppDb.db.query(
      'users',
      columns: ['role', 'active'],
      where: 'username = ?',
      whereArgs: [username.trim()],
      limit: 1,
    );
    if (rows.isEmpty) return false;
    return rows.first['role'] == Role.admin && (rows.first['active'] as int) == 1;
  }

  /// يحلّ حساب الأدمن للدخول بالبصمة دون كتابة اسم (v1.3.5):
  /// آخر أدمن دخل بالبصمة إن ما زال نشطًا، وإلا أول أدمن نشط.
  /// يُعاد null إن لم يوجد أي أدمن نشط.
  static Future<String?> resolveFingerprintAdmin() async {
    final last = Settings.get('last_fp_admin');
    if (last.isNotEmpty && await isAdminUser(last)) return last;
    final rows = await AppDb.db.query(
      'users',
      columns: ['username'],
      where: "role = 'admin' AND active = 1",
      orderBy: 'id',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['username'] as String;
  }

  /// دخول الأدمن بعد نجاح تحقق البصمة — يُستدعى بعد FingerprintService.authenticate().
  /// يعيد badCredentials إن لم يكن الحساب أدمن، وinactive إن كان موقوفًا.
  static Future<LoginResult> loginAsOwnerViaBiometric(String username) async {
    final rows = await AppDb.db.query('users', where: 'username = ?', whereArgs: [username.trim()], limit: 1);
    if (rows.isEmpty) return const LoginResult(LoginStatus.badCredentials);
    final u = rows.first;
    if (u['role'] != Role.admin) return const LoginResult(LoginStatus.badCredentials);
    if ((u['active'] as int) == 0) return const LoginResult(LoginStatus.inactive);
    return LoginResult(
      LoginStatus.ok,
      AuthUser(u['id'] as int, u['username'] as String, u['role'] as String, (u['must_change'] as int) == 1, u['avatar'] as String?),
    );
  }

  static Future<bool> hasPin(int userId) async {
    final rows = await AppDb.db.query('users', columns: ['pin_hash'], where: 'id = ?', whereArgs: [userId], limit: 1);
    return rows.isNotEmpty && rows.first['pin_hash'] != null;
  }

  static Future<int> createUser(String username, String password, String role, {bool mustChange = true}) async {
    final salt = newSalt();
    final id = await AppDb.db.insert('users', {
      'username': username.trim(),
      'password_hash': hash(password, salt),
      'salt': salt,
      'role': role,
      'must_change': mustChange ? 1 : 0,
      'active': 1,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    await Audit.log('إنشاء حساب', entity: 'user:$username', after: {'role': role});
    return id;
  }

  /// تغيير اسم المستخدم (فريد — يفشل إن كان الاسم مستخدمًا).
  static Future<void> renameUser(int userId, String newName) async {
    await AppDb.db.update(
      'users',
      {'username': newName.trim()},
      where: 'id = ?',
      whereArgs: [userId],
    );
    await Audit.log('تغيير اسم المستخدم', entity: 'user:$userId', after: {'username': newName.trim()});
  }

  static Future<void> changePassword(int userId, String newPassword) async {
    final salt = newSalt();
    await AppDb.db.update(
      'users',
      {'password_hash': hash(newPassword, salt), 'salt': salt, 'must_change': 0},
      where: 'id = ?',
      whereArgs: [userId],
    );
  }

  /// إعادة تعيين الأدمن لباسورد افتراضي → تغيير إجباري عند الدخول التالي.
  static Future<void> resetPassword(int userId, String tempPassword, String username) async {
    final salt = newSalt();
    await AppDb.db.update(
      'users',
      {'password_hash': hash(tempPassword, salt), 'salt': salt, 'must_change': 1},
      where: 'id = ?',
      whereArgs: [userId],
    );
    await Audit.log('إعادة تعيين كلمة مرور', entity: 'user:$username');
  }

  static Future<List<Map<String, Object?>>> users() =>
      AppDb.db.query('users', orderBy: 'role, username');

  // ===== باسورد الأدمن (مفتاح الإعدادات) =====
  static bool get adminPasswordSet => Settings.has('admin_hash');

  static Future<void> setAdminPassword(String password) async {
    final salt = newSalt();
    await Settings.set('admin_salt', salt);
    await Settings.set('admin_hash', hash(password, salt));
  }

  static bool verifyAdminPassword(String password) {
    if (!adminPasswordSet) return false;
    return _eq(hash(password, Settings.get('admin_salt')), Settings.get('admin_hash'));
  }

  static Future<bool> countUsersIsZero() async {
    final r = await AppDb.db.rawQuery('SELECT COUNT(*) c FROM users');
    return (r.first['c'] as int) == 0;
  }
}
