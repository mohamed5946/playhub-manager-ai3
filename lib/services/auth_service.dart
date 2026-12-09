import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';

const kMinPasswordLength = 4;

class AuthUser {
  final int id;
  final String username;
  final String role;
  final bool mustChange;
  const AuthUser(this.id, this.username, this.role, this.mustChange);

  AuthUser copyWith({bool? mustChange}) => AuthUser(id, username, role, mustChange ?? this.mustChange);
}

enum LoginStatus { ok, badCredentials, inactive }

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
      AuthUser(u['id'] as int, u['username'] as String, u['role'] as String, (u['must_change'] as int) == 1),
    );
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
