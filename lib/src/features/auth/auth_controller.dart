import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_constants.dart';
import '../../data/models/diagnostics_entry.dart';
import '../../data/models/user_role.dart';
import '../../data/services/recovery_service.dart';
import '../../providers.dart';
import 'auth_state.dart';

/// نتيجة عملية دخول أو إعداد.
class AuthResult {
  const AuthResult({
    required this.success,
    this.message,
    this.variableCode,
    this.recoveryKind,
  });

  final bool success;
  final String? message;

  /// الكود المتغيّر للاستعادة كما يُعرض مرة واحدة — بعد الإعداد
  /// الأولي أو بعد استعادة بالكود المتغيّر.
  final String? variableCode;

  /// نوع كود الاستعادة الذي نجح التحقق منه (`variable` أو `main`).
  final RecoveryCodeKind? recoveryKind;
}

/// تحكم المصادقة: الدخول، تغيير كلمة المرور الإجباري، وفتح الإعدادات.
class AuthController extends AsyncNotifier<AuthState> {
  /// كلمة المرور المستخدمة في آخر دخول بكلمة مرور — في الذاكرة فقط،
  /// ليتحقق تغيير كلمة المرور عند أول دخول أن الجديدة مختلفة عن
  /// المؤقتة. تُمسح بعد تغيير كلمة المرور أو تسجيل الخروج.
  String? _lastSignInPassword;

  @override
  Future<AuthState> build() async {
    final exists =
        await ref.watch(userRepositoryProvider).adminPasswordExists();
    return AuthState(setupRequired: !exists);
  }

  /// الحالة الحالية مخزّنة داخل AsyncValue.
  AuthState get _current => state.valueOrNull ?? const AuthState();

  void _update(AuthState next) {
    state = AsyncValue<AuthState>.data(next);
  }

  /// دخول موظف باسم مستخدم وكلمة مرور.
  Future<AuthResult> signIn(String username, String password) async {
    _update(_current.copyWith(busy: true, clearError: true));
    final repository = ref.read(userRepositoryProvider);
    final audit = ref.read(auditServiceProvider);
    final diagnostics = ref.read(diagnosticsServiceProvider);
    final trimmed = username.trim();

    try {
      final user = await repository.findByUsername(trimmed);
      if (user == null) {
        await audit.record(
          action: 'محاولة دخول',
          actor: trimmed.isEmpty ? '—' : trimmed,
          details: 'اسم مستخدم غير موجود',
        );
        return _fail('بيانات غير صحيحة');
      }

      if (!user.isActive) {
        await audit.record(
          action: 'محاولة دخول',
          actor: trimmed,
          actorUserId: user.id,
          details: 'الحساب معطّل',
        );
        return _fail('هذا الحساب معطّل — راجع الأدمن');
      }

      if (user.isLocked) {
        await audit.record(
          action: 'محاولة دخول',
          actor: trimmed,
          actorUserId: user.id,
          details: 'الحساب مقفل',
        );
        return _fail('الحساب مقفل مؤقتًا بعد محاولات فاشلة متكررة');
      }

      final valid = await ref
          .read(passwordServiceProvider)
          .verify(password, user.passwordHash);

      if (!valid) {
        await repository.registerFailedAttempt(user.id);
        await audit.record(
          action: 'محاولة دخول فاشلة',
          actor: trimmed,
          actorUserId: user.id,
          entityType: 'user',
          entityId: user.id,
          details: 'كلمة مرور خاطئة',
        );
        await diagnostics.log(
          level: DiagnosticsLevel.warning,
          category: 'auth',
          message: 'فشل التحقق من كلمة المرور',
          details: 'الحساب: $trimmed',
        );
        return _fail('كلمة المرور غير صحيحة');
      }

      await repository.resetFailedAttempts(user.id);
      await repository.setLastLogin(user.id);
      _lastSignInPassword = password;
      await audit.record(
        action: 'دخول',
        actor: trimmed,
        actorUserId: user.id,
        entityType: 'user',
        entityId: user.id,
        details: 'الدور: ${user.role.label}',
      );

      _update(
        _current.copyWith(
          user: user,
          passwordChangeRequired: user.mustChangePassword,
          busy: false,
          clearError: true,
        ),
      );
      return const AuthResult(success: true);
    } catch (error) {
      await diagnostics.log(
        level: DiagnosticsLevel.error,
        category: 'auth',
        message: 'خطأ أثناء محاولة الدخول',
        details: error.toString(),
      );
      return _fail('تعذّر إتمام الدخول — حاول مرة أخرى');
    }
  }

  /// دخول موظف برقم الموظف (PIN) — نفس قيود الدخول بكلمة المرور
  /// (الحساب الموقوف والمقفل ومحاولات الفشل المسجّلة).
  Future<AuthResult> signInWithPin(String username, String pin) async {
    _update(_current.copyWith(busy: true, clearError: true));
    final repository = ref.read(userRepositoryProvider);
    final audit = ref.read(auditServiceProvider);
    final diagnostics = ref.read(diagnosticsServiceProvider);
    final trimmed = username.trim();

    try {
      final user = await repository.findByUsername(trimmed);
      if (user == null) {
        await audit.record(
          action: 'محاولة دخول برقم الموظف',
          actor: trimmed.isEmpty ? '—' : trimmed,
          details: 'اسم مستخدم غير موجود',
        );
        return _fail('بيانات غير صحيحة');
      }

      if (!user.isActive) {
        await audit.record(
          action: 'محاولة دخول برقم الموظف',
          actor: trimmed,
          actorUserId: user.id,
          details: 'الحساب معطّل',
        );
        return _fail('هذا الحساب معطّل — راجع الأدمن');
      }

      if (user.isLocked) {
        await audit.record(
          action: 'محاولة دخول برقم الموظف',
          actor: trimmed,
          actorUserId: user.id,
          details: 'الحساب مقفل',
        );
        return _fail('الحساب مقفل مؤقتًا بعد محاولات فاشلة متكررة');
      }

      final stored = user.pinHash;
      if (stored == null) {
        return _fail('لم يُعيَّن رقم موظف (PIN) لهذا الحساب — راجع الأدمن');
      }

      final valid = await ref.read(passwordServiceProvider).verify(pin, stored);

      if (!valid) {
        await repository.registerFailedAttempt(user.id);
        await audit.record(
          action: 'محاولة دخول برقم موظف فاشلة',
          actor: trimmed,
          actorUserId: user.id,
          entityType: 'user',
          entityId: user.id,
          details: 'رقم موظف خاطئ',
        );
        await diagnostics.log(
          level: DiagnosticsLevel.warning,
          category: 'auth',
          message: 'فشل التحقق من رقم الموظف',
          details: 'الحساب: $trimmed',
        );
        return _fail('رقم الموظف غير صحيح');
      }

      await repository.resetFailedAttempts(user.id);
      await repository.setLastLogin(user.id);
      _lastSignInPassword = null;
      await audit.record(
        action: 'دخول برقم الموظف',
        actor: trimmed,
        actorUserId: user.id,
        entityType: 'user',
        entityId: user.id,
        details: 'الدور: ${user.role.label}',
      );

      _update(
        _current.copyWith(
          user: user,
          passwordChangeRequired: user.mustChangePassword,
          busy: false,
          clearError: true,
        ),
      );
      return const AuthResult(success: true);
    } catch (error) {
      await diagnostics.log(
        level: DiagnosticsLevel.error,
        category: 'auth',
        message: 'خطأ أثناء محاولة الدخول برقم الموظف',
        details: error.toString(),
      );
      return _fail('تعذّر إتمام الدخول — حاول مرة أخرى');
    }
  }

  /// تغيير كلمة المرور — إجباري عند أول دخول، أو من صفحة الحساب.
  ///
  /// [currentPassword]: عند تمريرها (صفحة الحساب) تُتحقق أولًا؛ خطأ
  /// فيها يسجّل محاولة فاشلة في عدّاد القفل المشترك ويُسجَّل في التدقيق،
  /// ولا يُحفظ شيء. بدونها (التغيير الإجباري بعد أول دخول) لا تُطلب،
  /// لأن الدخول نفسه أثبت الهوية للتو.
  Future<AuthResult> changePassword(
    String newPassword,
    String confirmation, {
    String? currentPassword,
  }) async {
    final user = _current.user;
    if (user == null) {
      return const AuthResult(success: false, message: 'لا يوجد حساب نشط');
    }
    if (newPassword != confirmation) {
      return const AuthResult(
        success: false,
        message: 'كلمتا المرور غير متطابقتين',
      );
    }
    if (newPassword.length < AppConstants.minPasswordLength) {
      return const AuthResult(
        success: false,
        message:
            'كلمة المرور يجب ألا تقل عن ${AppConstants.minPasswordLength} أحرف',
      );
    }
    if (currentPassword != null) {
      final matchesCurrent = await ref
          .read(passwordServiceProvider)
          .verify(currentPassword, user.passwordHash);
      if (!matchesCurrent) {
        await ref.read(userRepositoryProvider).registerFailedAttempt(user.id);
        await ref.read(auditServiceProvider).record(
              action: 'محاولة تغيير كلمة مرور فاشلة',
              actor: user.username,
              actorUserId: user.id,
              entityType: 'user',
              entityId: user.id,
              details: 'كلمة المرور الحالية غير صحيحة',
            );
        return const AuthResult(
          success: false,
          message: 'كلمة المرور الحالية غير صحيحة',
        );
      }
      final sameAsCurrent = await ref
          .read(passwordServiceProvider)
          .verify(newPassword, user.passwordHash);
      if (sameAsCurrent) {
        return const AuthResult(
          success: false,
          message: 'كلمة المرور الجديدة مطابقة للحالية',
        );
      }
    }

    _update(_current.copyWith(busy: true, clearError: true));
    try {
      final hash = await ref.read(passwordServiceProvider).hash(newPassword);
      await ref.read(userRepositoryProvider).setPasswordHash(
            user.id,
            hash,
            mustChangePassword: false,
          );
      await ref.read(userRepositoryProvider).resetFailedAttempts(user.id);
      _lastSignInPassword = null;
      await ref.read(auditServiceProvider).record(
            action: 'تغيير كلمة مرور موظف',
            actor: user.username,
            actorUserId: user.id,
            entityType: 'user',
            entityId: user.id,
            details: 'تم تغيير كلمة المرور بعد أول دخول',
          );

      final updated = await ref.read(userRepositoryProvider).findById(user.id);
      _update(
        _current.copyWith(
          user: updated ?? user,
          passwordChangeRequired: false,
          busy: false,
          clearError: true,
        ),
      );
      return const AuthResult(success: true);
    } catch (error) {
      await ref.read(diagnosticsServiceProvider).log(
            level: DiagnosticsLevel.error,
            category: 'auth',
            message: 'فشل تغيير كلمة المرور',
            details: error.toString(),
          );
      return _fail('تعذّر حفظ كلمة المرور');
    }
  }

  /// تغيير كلمة المرور عند أول دخول من النافذة الصغيرة — يحفظ الاسم
  /// المعروض أولًا إن تغيّر، ثم يغيّر كلمة المرور مع التحقق أنها
  /// مختلفة عن المؤقتة (بكلمة مرور الدخول المحفوظة في الذاكرة).
  Future<AuthResult> changeFirstLoginPassword(
    String newPassword,
    String confirmation, {
    String? displayName,
  }) async {
    final user = _current.user;
    if (user == null) {
      return const AuthResult(success: false, message: 'لا يوجد حساب نشط');
    }
    final trimmedName = displayName?.trim() ?? '';
    if (trimmedName.isNotEmpty && trimmedName != user.displayName) {
      await ref.read(userRepositoryProvider).updateUser(
            user.id,
            displayName: trimmedName,
          );
      await refreshCurrentUser();
    }
    return changePassword(
      newPassword,
      confirmation,
      currentPassword: _lastSignInPassword,
    );
  }

  /// الإعداد الأول: باسورد الأدمن + عدد الـ Partitions + سعر الساعة + حساب المالك.
  ///
  /// كل الخطوات تُنفَّذ في معاملة واحدة داخل `SetupService` — لو اتقفل
  /// التطبيق في النص ما تبقىش بيانات ناقصة.
  Future<AuthResult> completeSetup({
    required String adminPassword,
    required String adminPasswordConfirmation,
    required int partitionCount,
    required int baseHourlyRate,
    required String ownerUsername,
    required String ownerPassword,
    required String ownerPasswordConfirmation,
    String? variableCode,
    String? mainRecoveryCode,
  }) async {
    _update(_current.copyWith(busy: true, clearError: true));

    if (adminPassword != adminPasswordConfirmation) {
      return _fail('كلمتا مرور الأدمن غير متطابقتين');
    }
    if (adminPassword.length < AppConstants.minPasswordLength) {
      return const AuthResult(
        success: false,
        message:
            'باسورد الأدمن يجب ألا يقل عن ${AppConstants.minPasswordLength} أحرف',
      );
    }
    if (ownerPassword != ownerPasswordConfirmation) {
      return _fail('كلمتا مرور المالك غير متطابقتين');
    }
    if (ownerPassword.length < AppConstants.minPasswordLength) {
      return const AuthResult(
        success: false,
        message:
            'باسورد المالك يجب ألا يقل عن ${AppConstants.minPasswordLength} أحرف',
      );
    }
    if (ownerUsername.trim().isEmpty) {
      return const AuthResult(success: false, message: 'اسم المستخدم مطلوب');
    }
    if (partitionCount < 1) {
      return const AuthResult(
        success: false,
        message: 'عدد الـ Partitions يجب ألا يقل عن واحد',
      );
    }
    final trimmedMain = mainRecoveryCode?.trim() ?? '';
    if (trimmedMain.isNotEmpty &&
        RecoveryService.normalizeCode(trimmedMain).length <
            RecoveryService.minMainCodeLength) {
      return const AuthResult(
        success: false,
        message:
            'الكود الرئيسي للاستعادة يجب ألا يقل عن ${RecoveryService.minMainCodeLength} أحرف أو أرقام',
      );
    }

    try {
      final setup = ref.read(setupServiceProvider);
      final result = await setup.run(
        adminPassword: adminPassword,
        partitionCount: partitionCount,
        baseHourlyRate: baseHourlyRate,
        ownerUsername: ownerUsername.trim(),
        ownerPassword: ownerPassword,
        variableCode: variableCode,
        mainRecoveryCode: trimmedMain.isEmpty ? null : trimmedMain,
      );
      if (!result.success) {
        return _fail(result.message ?? 'تعذّر إتمام الإعداد الأولي');
      }

      await ref.read(auditServiceProvider).recordSystem(
            action: 'إعداد أولي',
            details:
                'تم إنشاء باسورد الأدمن و$partitionCount Partition وربط سعر الساعة',
          );

      final owner =
          await ref.read(userRepositoryProvider).findById(result.ownerId ?? 0);
      _update(
        _current.copyWith(
          user: owner,
          setupRequired: false,
          passwordChangeRequired: false,
          busy: false,
          clearError: true,
        ),
      );
      return AuthResult(success: true, variableCode: result.variableCode);
    } catch (error) {
      await ref.read(diagnosticsServiceProvider).log(
            level: DiagnosticsLevel.error,
            category: 'auth',
            message: 'فشل الإعداد الأولي',
            details: error.toString(),
          );
      return _fail('تعذّر إتمام الإعداد الأولي — حاول مرة أخرى');
    }
  }

  /// التحقق من كود استعادة (متغيّر أو رئيسي) من شاشة الدخول —
  /// لا يستهلك الكود؛ الاستهلاك عند إتمام تغيير كلمة المرور.
  Future<AuthResult> verifyRecoveryCode(String code) async {
    final recovery = ref.read(recoveryServiceProvider);
    if (await recovery.isRecoveryLocked()) {
      return const AuthResult(
        success: false,
        message: 'الاستعادة مقفلة مؤقتًا بعد محاولات فاشلة — حاول بعد 15 دقيقة',
      );
    }
    final kind = await recovery.verifyRecoveryCode(code);
    if (kind == null) {
      return const AuthResult(
        success: false,
        message: 'كود الاستعادة غير صحيح',
      );
    }
    return AuthResult(success: true, recoveryKind: kind);
  }

  /// إتمام الاستعادة بعد التحقق من الكود: تعيين كلمة مرور جديدة
  /// لحساب المالك مباشرة (لا يوجد مستخدم مسجّل دخوله هنا)، وتسجيل
  /// العملية في التدقيق. الكود المتغيّر يُستهلك ويُصدر كود جديد
  /// يُعرض مرة واحدة؛ الكود الرئيسي يبقى صالحًا.
  Future<AuthResult> completeRecovery({
    required RecoveryCodeKind kind,
    required String newPassword,
    required String confirmation,
  }) async {
    if (newPassword != confirmation) {
      return const AuthResult(
        success: false,
        message: 'كلمتا المرور غير متطابقتين',
      );
    }
    if (newPassword.length < AppConstants.minPasswordLength) {
      return const AuthResult(
        success: false,
        message:
            'كلمة المرور يجب ألا تقل عن ${AppConstants.minPasswordLength} أحرف',
      );
    }
    final repository = ref.read(userRepositoryProvider);
    final owner = await repository.findOwner();
    if (owner == null) {
      return const AuthResult(
        success: false,
        message: 'تعذّرت الاستعادة — حساب المالك غير موجود',
      );
    }
    try {
      final hash = await ref.read(passwordServiceProvider).hash(newPassword);
      await repository.setPasswordHash(
        owner.id,
        hash,
        mustChangePassword: false,
      );
      await repository.resetFailedAttempts(owner.id);
      String? newVariableCode;
      if (kind == RecoveryCodeKind.variable) {
        newVariableCode =
            await ref.read(recoveryServiceProvider).consumeVariableCode();
      }
      await ref.read(auditServiceProvider).record(
            action: 'استعادة كلمة مرور المالك',
            actor: owner.username,
            actorUserId: owner.id,
            entityType: 'user',
            entityId: owner.id,
            details: kind == RecoveryCodeKind.variable
                ? 'بالكود المتغيّر — أُصدر كود جديد'
                : 'بالكود الرئيسي — الكود يبقى صالحًا',
          );
      return AuthResult(success: true, variableCode: newVariableCode);
    } catch (error) {
      await ref.read(diagnosticsServiceProvider).log(
            level: DiagnosticsLevel.error,
            category: 'auth',
            message: 'فشل إتمام استعادة كلمة المرور',
            details: error.toString(),
          );
      return _fail('تعذّرت الاستعادة — حاول مرة أخرى');
    }
  }

  /// التحقق من كود دعوة أدوات المطور — النجاح يفتح الأدوات
  /// للجلسة فقط.
  Future<AuthResult> verifyDevInvite(String code) async {
    final recovery = ref.read(recoveryServiceProvider);
    if (await recovery.isDevInviteLocked()) {
      return const AuthResult(
        success: false,
        message: 'بوابة أدوات المطور مقفلة مؤقتًا — حاول بعد 15 دقيقة',
      );
    }
    final valid = await recovery.verifyDevInvite(code);
    if (!valid) {
      return const AuthResult(
        success: false,
        message: 'كود الدعوة غير صحيح',
      );
    }
    _update(_current.copyWith(devToolsUnlocked: true, clearError: true));
    return const AuthResult(success: true);
  }

  /// فتح الإعدادات باسم مدير وكلمة مروره — يتحقق من جدول المستخدمين
  /// (مالك أو مدير نشط فقط)، بعدّاد القفل نفسه المستخدم في الدخول:
  /// 5 محاولات فاشلة تقفل الحساب 15 دقيقة. كل فشل — كلمة مرور خاطئة
  /// أو حساب مقفل أو معطّل — يرجع الخطأ العام نفسه بلا تسرّب للدور.
  Future<AuthResult> unlockSettings(int userId, String password) async {
    const genericError = 'اسم أو كلمة مرور غير صحيحة';
    final repository = ref.read(userRepositoryProvider);
    final target = await repository.findById(userId);
    final currentUser = _current.user;
    if (target == null ||
        (target.role != UserRole.owner &&
            target.role != UserRole.manager) ||
        !target.isActive) {
      await ref.read(auditServiceProvider).record(
            action: 'محاولة فتح الإعدادات',
            actor: currentUser?.username ?? '—',
            actorUserId: currentUser?.id,
            details: 'محاولة فتح باسم غير مصرّح',
          );
      return const AuthResult(success: false, message: genericError);
    }
    if (target.isLocked) {
      await ref.read(auditServiceProvider).record(
            action: 'محاولة فتح الإعدادات',
            actor: currentUser?.username ?? '—',
            actorUserId: currentUser?.id,
            details: 'محاولة فتح باسم ${target.username} — الحساب مقفل',
          );
      return const AuthResult(success: false, message: genericError);
    }
    final valid =
        await ref.read(passwordServiceProvider).verify(password, target.passwordHash);
    if (!valid) {
      await repository.registerFailedAttempt(target.id);
      await ref.read(auditServiceProvider).record(
            action: 'محاولة فتح الإعدادات',
            actor: currentUser?.username ?? '—',
            actorUserId: currentUser?.id,
            details: 'محاولة فتح باسم ${target.username} — كلمة مرور خاطئة',
          );
      await ref.read(diagnosticsServiceProvider).log(
            level: DiagnosticsLevel.warning,
            category: 'security',
            message: 'محاولة فتح الإعدادات بكلمة مرور غير صحيحة',
          );
      return const AuthResult(success: false, message: genericError);
    }
    await repository.resetFailedAttempts(target.id);
    _update(_current.copyWith(settingsUnlocked: true, clearError: true));
    await ref.read(auditServiceProvider).record(
          action: 'فتح الإعدادات',
          actor: target.username,
          actorUserId: target.id,
          details: 'تم فتح الإعدادات باسم المدير',
        );
    return const AuthResult(success: true);
  }

  /// يتحقق من باسورد الأدمن — يُستخدم لموافقة الأدمن على عمليات حساسة
  /// مثل حذف صنف من فاتورة جلسة قيد التشغيل بواسطة الكاشير.
  Future<bool> verifyAdminPassword(String password) async {
    final hash = await ref.read(userRepositoryProvider).adminPasswordHash();
    if (hash == null) {
      return false;
    }
    return ref.read(passwordServiceProvider).verify(password, hash);
  }

  /// يعيد قراءة المستخدم الحالي من قاعدة البيانات ويحدّث الحالة —
  /// بعد تغيير الاسم أو الصورة من صفحة الحساب، لتظهر فورًا في
  /// بطاقة الترحيب والشريط العلوي بلا إعادة دخول (AC2/AC4).
  Future<void> refreshCurrentUser() async {
    final user = _current.user;
    if (user == null) {
      return;
    }
    final updated = await ref.read(userRepositoryProvider).findById(user.id);
    if (updated != null) {
      _update(_current.copyWith(user: updated));
    }
  }

  /// قفل الإعدادات عند الخروج منها.
  void lockSettings() {
    if (!_current.settingsUnlocked) {
      return;
    }
    _update(_current.copyWith(settingsUnlocked: false));
  }

  /// تسجيل الخروج.
  Future<void> signOut() async {
    _lastSignInPassword = null;
    final current = _current;
    if (current.user != null) {
      await ref.read(auditServiceProvider).record(
            action: 'خروج',
            actor: current.user!.username,
            actorUserId: current.user!.id,
            details: 'تسجيل خروج من النظام',
          );
    }
    _update(const AuthState());
  }

  /// تغيير باسورد الأدمن من إعدادات الأدمن.
  Future<void> resetAdminPassword(String newPassword) async {
    final hash = await ref.read(passwordServiceProvider).hash(newPassword);
    await ref.read(userRepositoryProvider).saveAdminPassword(hash);
  }

  AuthResult _fail(String message) {
    _update(_current.copyWith(busy: false, error: message));
    return AuthResult(success: false, message: message);
  }
}

final authControllerProvider =
    AsyncNotifierProvider<AuthController, AuthState>(AuthController.new);
