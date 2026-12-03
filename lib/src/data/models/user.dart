import 'user_role.dart';

/// حساب موظف أو أدمن مخزّن في قاعدة البيانات المحلية.
class User {
  const User({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.passwordHash,
    required this.mustChangePassword,
    required this.isActive,
    required this.failedAttempts,
    required this.createdAt,
    this.pinHash,
    this.lockedUntil,
    this.lastLoginAt,
    this.photoPath,
  });

  final int id;
  final String username;
  final String displayName;
  final UserRole role;
  final String passwordHash;

  /// بصمة رقم الموظف (PIN) المشفّرة — null تعني لم يُعيَّن PIN بعد.
  final String? pinHash;
  final bool mustChangePassword;
  final bool isActive;
  final int failedAttempts;
  final DateTime createdAt;
  final DateTime? lockedUntil;
  final DateTime? lastLoginAt;

  /// مسار الصورة النسبي تحت مجلد البرنامج — `user_photos/<id>.jpg`.
  final String? photoPath;

  bool get isLocked =>
      lockedUntil != null && lockedUntil!.isAfter(DateTime.now());

  factory User.fromMap(Map<String, Object?> map) => User(
        id: map['id'] as int,
        username: map['username'] as String,
        displayName: (map['display_name'] as String?) ?? '',
        role: UserRole.fromName(map['role'] as String),
        passwordHash: map['password_hash'] as String,
        pinHash: map['pin_hash'] as String?,
        mustChangePassword: (map['must_change_password'] as int? ?? 0) == 1,
        isActive: (map['is_active'] as int? ?? 1) == 1,
        failedAttempts: (map['failed_attempts'] as int? ?? 0),
        createdAt: DateTime.parse(map['created_at'] as String),
        lockedUntil: map['locked_until'] == null
            ? null
            : DateTime.parse(map['locked_until'] as String),
        lastLoginAt: map['last_login_at'] == null
            ? null
            : DateTime.parse(map['last_login_at'] as String),
        photoPath: map['photo_path'] as String?,
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'username': username,
        'display_name': displayName,
        'role': role.name,
        'password_hash': passwordHash,
        'pin_hash': pinHash,
        'must_change_password': mustChangePassword ? 1 : 0,
        'is_active': isActive ? 1 : 0,
        'failed_attempts': failedAttempts,
        'created_at': createdAt.toIso8601String(),
        'locked_until': lockedUntil?.toIso8601String(),
        'last_login_at': lastLoginAt?.toIso8601String(),
        'photo_path': photoPath,
      };
}
