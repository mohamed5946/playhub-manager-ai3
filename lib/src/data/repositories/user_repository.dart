import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/app_constants.dart';
import '../db/app_database.dart';
import '../models/user.dart';
import '../models/user_role.dart';

/// حسابات المستخدمين وباسورد الأدمن — كلها في SQLite المحلية.
class UserRepository {
  UserRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  Future<bool> adminPasswordExists() async {
    final rows = await _db.query('admin_credentials', where: 'id = 1');
    return rows.isNotEmpty;
  }

  Future<String?> adminPasswordHash() async {
    final rows = await _db.query(
      'admin_credentials',
      columns: <String>['password_hash'],
      where: 'id = 1',
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.first['password_hash'] as String;
  }

  Future<void> saveAdminPassword(
    String passwordHash, {
    DatabaseExecutor? executor,
  }) async {
    final now = DateTime.now().toIso8601String();
    await (executor ?? _db).insert(
      'admin_credentials',
      <String, Object?>{
        'id': 1,
        'password_hash': passwordHash,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<User?> findByUsername(String username) async {
    final rows = await _db.query(
      'users',
      where: 'username = ?',
      whereArgs: <Object?>[username.trim()],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return User.fromMap(rows.first);
  }

  Future<User?> findById(int id) async {
    final rows = await _db.query(
      'users',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return User.fromMap(rows.first);
  }

  /// حساب المالك — الوحيد الذي تُستعاد كلمة مروره بأكواد الاستعادة.
  Future<User?> findOwner() async {
    final rows = await _db.query(
      'users',
      where: 'role = ?',
      whereArgs: <Object?>[UserRole.owner.name],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return User.fromMap(rows.first);
  }

  Future<List<User>> listUsers() async {
    final rows = await _db.query('users', orderBy: 'username ASC');
    return rows.map(User.fromMap).toList();
  }

  Future<int> createUser({
    required String username,
    required String displayName,
    required UserRole role,
    required String passwordHash,
    bool mustChangePassword = true,
    DatabaseExecutor? executor,
  }) async {
    final now = DateTime.now().toIso8601String();
    return (executor ?? _db).insert('users', <String, Object?>{
      'username': username.trim(),
      'display_name': displayName.trim(),
      'role': role.name,
      'password_hash': passwordHash,
      'must_change_password': mustChangePassword ? 1 : 0,
      'is_active': 1,
      'failed_attempts': 0,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateUser(
    int id, {
    String? displayName,
    String? username,
    UserRole? role,
    bool? isActive,
    String? photoPath,
    bool clearPhotoPath = false,
    DatabaseExecutor? executor,
  }) async {
    final values = <String, Object?>{
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (displayName != null) {
      values['display_name'] = displayName.trim();
    }
    if (username != null) {
      values['username'] = username.trim();
    }
    if (role != null) {
      values['role'] = role.name;
    }
    if (isActive != null) {
      values['is_active'] = isActive ? 1 : 0;
    }
    if (clearPhotoPath) {
      values['photo_path'] = null;
    } else if (photoPath != null) {
      values['photo_path'] = photoPath;
    }
    await (executor ?? _db)
        .update('users', values, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// تعيين بصمة كلمة مرور جديدة.
  ///
  /// [mustChangePassword]: null تعني اترك العلم كما هو؛ true تعني
  /// أجبر تغيير كلمة المرور عند الدخول التالي (إعادة تعيين الأدمن)؛
  /// false تعني ألغِ الإجبار (تغيير المستخدم لكلمة مروره بنفسه).
  Future<void> setPasswordHash(
    int id,
    String passwordHash, {
    bool? mustChangePassword,
    DatabaseExecutor? executor,
  }) async {
    final values = <String, Object?>{
      'password_hash': passwordHash,
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (mustChangePassword != null) {
      values['must_change_password'] = mustChangePassword ? 1 : 0;
    }
    await (executor ?? _db)
        .update('users', values, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  /// تعيين رقم موظف (PIN) مشفّر لحساب — يُستخدم للدخول السريع.
  Future<void> setPinHash(int id, String pinHash) async {
    await _db.update(
      'users',
      <String, Object?>{
        'pin_hash': pinHash,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// إلغاء رقم الموظف (PIN) من الحساب.
  Future<void> clearPinHash(int id) async {
    await _db.update(
      'users',
      <String, Object?>{
        'pin_hash': null,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  /// يسجّل محاولة فاشلة ويقفل الحساب عند تجاوز الحد.
  Future<void> registerFailedAttempt(int id) async {
    final user = await findById(id);
    if (user == null) {
      return;
    }
    final attempts = user.failedAttempts + 1;
    final values = <String, Object?>{
      'failed_attempts': attempts,
      'updated_at': DateTime.now().toIso8601String(),
    };
    if (attempts >= AppConstants.maxFailedAttempts) {
      values['locked_until'] =
          DateTime.now().add(AppConstants.lockoutDuration).toIso8601String();
    }
    await _db
        .update('users', values, where: 'id = ?', whereArgs: <Object?>[id]);
  }

  Future<void> resetFailedAttempts(int id) async {
    await _db.update(
      'users',
      <String, Object?>{
        'failed_attempts': 0,
        'locked_until': null,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> setLastLogin(int id) async {
    await _db.update(
      'users',
      <String, Object?>{
        'last_login_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<bool> hasSessions(int id) async {
    final rows = await _db.query(
      'sessions',
      columns: <String>['id'],
      where: 'employee_id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<void> deleteUser(int id) async {
    await _db.delete('users', where: 'id = ?', whereArgs: <Object?>[id]);
  }
}
