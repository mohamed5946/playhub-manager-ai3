import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../core/avatars.dart';
import '../core/permissions.dart';
import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';
import 'password_service.dart';
import 'recovery_crypto_service.dart';

const kMinPasswordLength = 4;
const kMinPinLength = 4;
const kMaxPinLength = 6;

class AuthUser {
  final int id;
  final String username;
  final String role;
  final bool mustChange;
  final String? avatar;

  /// صلاحيات الصفحات المضبوطة لهذا الموظف (v1.3.7) — null يعني
  /// لم تُضبط بعد فيكمل بصلاحيات دوره، وقائمة تعني المفعّل فقط.
  final List<String>? pagePerms;
  const AuthUser(this.id, this.username, this.role, this.mustChange,
      [this.avatar, this.pagePerms]);

  AuthUser copyWith(
          {bool? mustChange, String? avatar, bool clearAvatar = false}) =>
      AuthUser(id, username, role, mustChange ?? this.mustChange,
          clearAvatar ? null : (avatar ?? this.avatar), pagePerms);

  /// فك صلاحيات الصفحات المحفوظة JSON — أي قيمة تالفة تعني null
  /// (صلاحيات الدور) بدل قفل الموظف بره البرنامج.
  static List<String>? parsePagePerms(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      final v = jsonDecode(raw);
      if (v is List) return [for (final e in v) '$e'];
    } catch (_) {}
    return null;
  }
}

enum LoginStatus { ok, badCredentials, badUsername, badPassword, inactive, noPin }

class LoginResult {
  final LoginStatus status;
  final AuthUser? user;
  const LoginResult(this.status, [this.user]);
}

class AuthService {
  /// هاش الدخول القديم (قبل v1.3.7): SHA-256 مع Salt وتكرار 5000 مرة.
  /// للتحقق من الحسابات القديمة فقط — لا يُستخدم لحفظ باسورد جديد أبدًا؛
  /// الجديد كله Argon2id عبر [PasswordService] (نفس بنية PIN والأكواد).
  static String legacyHash(String password, String salt) {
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

  /// هل الهاش المحفوظ بصيغة Argon2id (PHC)؟ غير ذلك = صيغة قديمة.
  static bool _isArgon(String stored) => stored.startsWith(r'$argon2id$');

  /// تحقق موحّد من باسورد دخول بصيغتيه: Argon2id للجديد، وSHA-256
  /// المكرر مع Salt للقديم حتى يُرقَّى عند أول دخول ناجح لصاحبه.
  static Future<bool> _verifyPassword(
      String password, String stored, String? salt) async {
    if (_isArgon(stored)) return PasswordService.verify(password, stored);
    return _eq(legacyHash(password, salt ?? ''), stored);
  }

  /// قواعد كلمة المرور (القسم 4.2): تطابق الحقلين + حد أدنى للطول.
  static String? validateNew(String a, String b) {
    if (a.length < kMinPasswordLength)
      return 'كلمة المرور لا تقل عن $kMinPasswordLength أحرف';
    if (a != b) return 'الحقلان غير متطابقين';
    return null;
  }

  // ===== المستخدمون =====
  static Future<LoginResult> login(String username, String password) async {
    final rows = await AppDb.db.query('users',
        where: 'username = ?', whereArgs: [username.trim()], limit: 1);
    if (rows.isEmpty) return const LoginResult(LoginStatus.badUsername);
    final u = rows.first;
    final stored = u['password_hash'] as String;
    if (!await _verifyPassword(password, stored, u['salt'] as String?)) {
      await Diag.warn('auth', 'محاولة دخول فاشلة');
      return const LoginResult(LoginStatus.badPassword);
    }
    if ((u['active'] as int) == 0)
      return const LoginResult(LoginStatus.inactive);
    // ترقية تلقائية: أول دخول ناجح لحساب قديم يحوّل هاشه إلى Argon2id
    // في القاعدة فورًا (Salt القديم يُفرَّغ؛ العمود NOT NULL فيبقى '').
    if (!_isArgon(stored)) {
      await AppDb.db.update(
        'users',
        {'password_hash': await PasswordService.hash(password), 'salt': ''},
        where: 'id = ?',
        whereArgs: [u['id']],
      );
      await Diag.info('auth', 'تُرقّي هاش دخول قديم إلى Argon2id');
    }
    // تغطية استعادة تلقائية (صفحة Developer المستقلة): أي مستخدم كلمته
    // اتعملت قبل تفعيل المفتاح العام — أو نسخته بمفتاح سابق — أول
    // دخول ناجح بالباسورد يعمل نسخته المشفرة من الباسورد المدخَل.
    // المتغطي بالمفتاح الحالي لا تتكرر نسخته كل دخول.
    await RecoveryCryptoService.ensureCoveredForUser(u['id'] as int, password);
    return LoginResult(
      LoginStatus.ok,
      AuthUser(u['id'] as int, u['username'] as String, u['role'] as String,
          (u['must_change'] as int) == 1, u['avatar'] as String?,
          AuthUser.parsePagePerms(u['page_perms'])),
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
    final rows = await AppDb.db.query('users',
        where: 'username = ?', whereArgs: [username.trim()], limit: 1);
    if (rows.isEmpty) return const LoginResult(LoginStatus.badUsername);
    final u = rows.first;
    if ((u['active'] as int) == 0)
      return const LoginResult(LoginStatus.inactive);
    final stored = u['pin_hash'] as String?;
    if (stored == null) return const LoginResult(LoginStatus.noPin);
    if (!await PasswordService.verify(pin, stored)) {
      await Diag.warn('auth', 'محاولة دخول برقم موظف فاشلة');
      return const LoginResult(LoginStatus.badPassword);
    }
    return LoginResult(
      LoginStatus.ok,
      AuthUser(u['id'] as int, u['username'] as String, u['role'] as String,
          (u['must_change'] as int) == 1, u['avatar'] as String?,
          AuthUser.parsePagePerms(u['page_perms'])),
    );
  }

  /// يضبط الأدمن رقم موظف لحساب (أو يغيّره) — يُحفظ بصمة فقط.
  static Future<void> setPin(int userId, String pin) async {
    final err = validatePin(pin);
    if (err != null) throw Exception(err);
    final hash = await PasswordService.hash(pin);
    await AppDb.db.update('users', {'pin_hash': hash},
        where: 'id = ?', whereArgs: [userId]);
    await Audit.log('تعيين رقم موظف (PIN)', entity: 'user:$userId');
  }

  /// يزيل الأدمن رقم الموظف من حساب.
  static Future<void> clearPin(int userId) async {
    await AppDb.db.update('users', {'pin_hash': null},
        where: 'id = ?', whereArgs: [userId]);
    await Audit.log('إزالة رقم موظف (PIN)', entity: 'user:$userId');
  }

  // ===== الأفاتار (v1.3.4) =====
  /// يختار المستخدم شخصيته من بروفايله. البوس (char-7) للأدمن فقط —
  /// يُرفض للموظفين هنا أيضًا (لا يعتمد على إخفائه في الواجهة فقط).
  static Future<void> setAvatar(int userId, String key) async {
    if (!kAvatars.containsKey(key)) throw Exception('شخصية غير معروفة');
    final rows = await AppDb.db.query('users',
        columns: ['role'], where: 'id = ?', whereArgs: [userId], limit: 1);
    if (rows.isEmpty) throw Exception('حساب غير موجود');
    if (key == kAvatarBossKey && rows.first['role'] != Role.admin) {
      throw Exception('شخصية المدير للأدمن فقط');
    }
    await AppDb.db
        .update('users', {'avatar': key}, where: 'id = ?', whereArgs: [userId]);
    await Audit.log('تغيير الأفاتار',
        entity: 'user:$userId', after: {'avatar': key});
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
    return rows.first['role'] == Role.admin &&
        (rows.first['active'] as int) == 1;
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
    final rows = await AppDb.db.query('users',
        where: 'username = ?', whereArgs: [username.trim()], limit: 1);
    if (rows.isEmpty) return const LoginResult(LoginStatus.badCredentials);
    final u = rows.first;
    if (u['role'] != Role.admin)
      return const LoginResult(LoginStatus.badCredentials);
    if ((u['active'] as int) == 0)
      return const LoginResult(LoginStatus.inactive);
    return LoginResult(
      LoginStatus.ok,
      AuthUser(u['id'] as int, u['username'] as String, u['role'] as String,
          (u['must_change'] as int) == 1, u['avatar'] as String?,
          AuthUser.parsePagePerms(u['page_perms'])),
    );
  }

  static Future<bool> hasPin(int userId) async {
    final rows = await AppDb.db.query('users',
        columns: ['pin_hash'], where: 'id = ?', whereArgs: [userId], limit: 1);
    return rows.isNotEmpty && rows.first['pin_hash'] != null;
  }

  static Future<int> createUser(String username, String password, String role,
      {bool mustChange = true,
      String? fullName,
      double salary = 0,
      int? hireDate,
      int graceMinutes = 10,
      String deductionKind = 'per_minute',
      double deductionValue = 0}) async {
    final id = await AppDb.db.insert('users', {
      'username': username.trim(),
      'password_hash': await PasswordService.hash(password),
      'salt': '', // Argon2id يحمل Saltه داخله؛ العمود القديم يبقى فارغًا.
      'role': role,
      'must_change': mustChange ? 1 : 0,
      'active': 1,
      'full_name': fullName,
      'salary': salary,
      'hire_date': hireDate,
      'grace_minutes': graceMinutes,
      'deduction_kind': deductionKind,
      'deduction_value': deductionValue,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    await Audit.log('إنشاء حساب',
        entity: 'user:$username', after: {'role': role});
    // v1.3.7 (بند 10): نسخة مشفرة من كلمة مرور أي مستخدم بالمفتاح
    // العام المضمّن — للاستعادة بالمفتاح الخاص فقط. بلا مفتاح عام
    // لا تُحفظ نسخة ولا يتعطل الإنشاء (الدالة لا ترمي استثناء أبدًا).
    await RecoveryCryptoService.storeEncryptedForUser(id, password);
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
    await Audit.log('تغيير اسم المستخدم',
        entity: 'user:$userId', after: {'username': newName.trim()});
  }

  static Future<void> changePassword(int userId, String newPassword) async {
    await AppDb.db.update(
      'users',
      {
        'password_hash': await PasswordService.hash(newPassword),
        'salt': '',
        'must_change': 0
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
    await _storeEncryptedForUser(userId, newPassword);
  }

  /// v1.3.7 (بند 10): تحديث النسخة المشفرة عند تغيير/إعادة تعيين
  /// كلمة مرور أي مستخدم، أيًا كان دوره.
  static Future<void> _storeEncryptedForUser(
      int userId, String password) async {
    await RecoveryCryptoService.storeEncryptedForUser(userId, password);
  }

  /// إعادة تعيين الأدمن لباسورد افتراضي → تغيير إجباري عند الدخول التالي.
  static Future<void> resetPassword(
      int userId, String tempPassword, String username) async {
    await AppDb.db.update(
      'users',
      {
        'password_hash': await PasswordService.hash(tempPassword),
        'salt': '',
        'must_change': 1
      },
      where: 'id = ?',
      whereArgs: [userId],
    );
    await Audit.log('إعادة تعيين كلمة مرور', entity: 'user:$username');
    await _storeEncryptedForUser(userId, tempPassword);
  }

  static Future<List<Map<String, Object?>>> users() =>
      AppDb.db.query('users', orderBy: 'role, username');

  // ===== باسورد الأدمن (مفتاح الإعدادات) =====
  static bool get adminPasswordSet => Settings.has('admin_hash');

  static Future<void> setAdminPassword(String password) async {
    await Settings.set('admin_salt', '');
    await Settings.set('admin_hash', await PasswordService.hash(password));
    // v1.3.7 (بند 10): مفتاح الإعدادات هو كلمة مرور المالك نفسها —
    // تُحدَّث نسختها المشفرة معه (بلا مفتاح عام: لا نسخة، بلا تعطيل).
    await RecoveryCryptoService.storeEncryptedOwnerPassword(password);
  }

  /// تحقق من مفتاح الإعدادات بصيغتيه؛ القديم الناجح يُرقَّى إلى
  /// Argon2id فورًا (نفس ترقية دخول الحسابات) فلا يُقفل أحد بره.
  static Future<bool> verifyAdminPassword(String password) async {
    if (!adminPasswordSet) return false;
    final stored = Settings.get('admin_hash');
    final ok =
        await _verifyPassword(password, stored, Settings.get('admin_salt'));
    if (ok && !_isArgon(stored)) {
      await Settings.set('admin_salt', '');
      await Settings.set('admin_hash', await PasswordService.hash(password));
      await Diag.info('auth', 'تُرقّي مفتاح إعدادات قديم إلى Argon2id');
    }
    return ok;
  }

  // ===== استعادة بالمفتاحين: تفعيل وتغطية (صفحة Developer المستقلة) =====

  /// تحقق صرف من باسورد حساب أدمن نشط ضد هاشه — بلا دخول وبلا
  /// أي أثر جانبي. يرجع صف الحساب عند النجاح، وnull عند باسورد
  /// غلط أو حساب غير أدمن/موقوف/غير موجود.
  static Future<Map<String, Object?>?> _verifiedAdmin(
      String username, String password) async {
    final rows = await AppDb.db.query('users',
        where: 'username = ?', whereArgs: [username.trim()], limit: 1);
    if (rows.isEmpty) return null;
    final u = rows.first;
    if (u['role'] != Role.admin || (u['active'] as int) == 0) return null;
    if (!await _verifyPassword(
        password, u['password_hash'] as String, u['salt'] as String?))
      return null;
    return u;
  }

  /// تفعيل مفتاح عام ملصوق في صفحة Developer المستقلة: يتحقق من صيغة
  /// المفتاح ثم من باسورد الأدمن الحالي ضد الهاش، وبعدها فقط
  /// يُحفظ المفتاح وتُعمل النسخة المشفرة لهذا الحساب فورًا — من
  /// غير تغيير الباسورد. باسورد غلط أو صيغة غلط = لا يتغير شيء
  /// إطلاقًا (لا مفتاح يُحفظ ولا نسخة تُعمل). يرجع رسالة الخطأ
  /// أو null عند النجاح. بلا حسابات أدمن: يُتحقق من مفتاح
  /// الإعدادات القديم وتُعمل نسخته.
  static Future<String?> activateRecoveryPublicKey({
    required String keyInput,
    required String username,
    required String password,
  }) async {
    final parsed = RecoveryCryptoService.parsePublicKeyInput(keyInput);
    if (parsed.key == null) return parsed.error;
    final admins = await AppDb.db.query('users',
        columns: ['id'], where: "role = 'admin' AND active = 1", limit: 1);
    if (admins.isEmpty) {
      if (!await verifyAdminPassword(password))
        return 'كلمة مرور الأدمن غير صحيحة — لم يتفعّل المفتاح.';
      final err = await RecoveryCryptoService.savePastedPublicKey(parsed.key!);
      if (err != null) return err;
      await RecoveryCryptoService.storeEncryptedOwnerPassword(password);
      return null;
    }
    final admin = await _verifiedAdmin(username, password);
    if (admin == null)
      return 'كلمة مرور الأدمن غير صحيحة — لم يتفعّل المفتاح ولم تُعمل نسخة.';
    final err = await RecoveryCryptoService.savePastedPublicKey(parsed.key!);
    if (err != null) return err;
    final covered = await RecoveryCryptoService.storeEncryptedForUser(
        admin['id'] as int, password);
    if (!covered)
      return 'تفعّل المفتاح لكن تعذّر عمل النسخة المشفرة — جرّب «تغطية دلوقتي».';
    await Audit.log('تفعيل مفتاح عام وتغطية حساب أدمن بالاستعادة',
        entity: 'user:${admin['username']}');
    return null;
  }

  /// «تغطية دلوقتي» لأي مستخدم لسه مش متغطي بالمفتاح الفعّال:
  /// تأكيد باسورده الحالي ثم عمل نسخته المشفرة فورًا، من غير
  /// تغيير الباسورد. باسورد غلط = لا شيء يتغير.
  static Future<String?> coverUserNow(
      {required String username, required String password}) async {
    if (!RecoveryCryptoService.hasPublicKey) {
      return 'لا يوجد مفتاح عام فعّال — الصق مفتاحًا في صفحة Developer المستقلة أولًا.';
    }
    final rows = await AppDb.db.query('users',
        where: 'username = ?', whereArgs: [username.trim()], limit: 1);
    if (rows.isEmpty ||
        (rows.first['active'] as int) == 0 ||
        !await _verifyPassword(password, rows.first['password_hash'] as String,
            rows.first['salt'] as String?)) {
      return 'كلمة مرور الحساب غير صحيحة — لم تُعمل نسخة.';
    }
    final covered = await RecoveryCryptoService.storeEncryptedForUser(
        rows.first['id'] as int, password);
    if (!covered) return 'تعذّر عمل النسخة المشفرة.';
    await Audit.log('تغطية مستخدم بالاستعادة بالمفتاحين',
        entity: 'user:$username');
    return null;
  }

  /// توافق مع الاسم القديم — التغطية بقت لكل المستخدمين.
  static Future<String?> coverAdminNow(
          {required String username, required String password}) =>
      coverUserNow(username: username, password: password);

  static Future<bool> countUsersIsZero() async {
    final r = await AppDb.db.rawQuery('SELECT COUNT(*) c FROM users');
    return (r.first['c'] as int) == 0;
  }
}
