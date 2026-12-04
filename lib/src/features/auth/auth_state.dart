import '../../data/models/user.dart';

/// حالة المصادقة الحالية.
class AuthState {
  const AuthState({
    this.user,
    this.setupRequired = false,
    this.passwordChangeRequired = false,
    this.settingsUnlocked = false,
    this.devToolsUnlocked = false,
    this.busy = false,
    this.error,
  });

  /// الموظف المسجّل دخوله إن وُجد.
  final User? user;

  /// أول تشغيل: لم يُنشأ باسورد الأدمن بعد.
  final bool setupRequired;

  /// الموظف داخل لكن النظام يفرض عليه تغيير كلمة المرور.
  final bool passwordChangeRequired;

  /// الإعدادات مفتوحة بباسورد الأدمن.
  final bool settingsUnlocked;

  /// أدوات المطور مفتوحة بكود الدعوة — للجلسة فقط، تُقفل عند
  /// تسجيل الخروج أو إعادة تشغيل البرنامج.
  final bool devToolsUnlocked;

  /// عملية جارية.
  final bool busy;

  /// رسالة خطأ ظاهرة.
  final String? error;

  bool get isAuthenticated => user != null && !passwordChangeRequired;

  AuthState copyWith({
    User? user,
    bool clearUser = false,
    bool? setupRequired,
    bool? passwordChangeRequired,
    bool? settingsUnlocked,
    bool? devToolsUnlocked,
    bool? busy,
    String? error,
    bool clearError = false,
  }) =>
      AuthState(
        user: clearUser ? null : (user ?? this.user),
        setupRequired: setupRequired ?? this.setupRequired,
        passwordChangeRequired:
            passwordChangeRequired ?? this.passwordChangeRequired,
        settingsUnlocked: settingsUnlocked ?? this.settingsUnlocked,
        devToolsUnlocked: devToolsUnlocked ?? this.devToolsUnlocked,
        busy: busy ?? this.busy,
        error: clearError ? null : (error ?? this.error),
      );
}
