import 'dart:math';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../core/app_constants.dart';
import '../db/app_database.dart';
import '../models/diagnostics_entry.dart';
import 'audit_service.dart';
import 'diagnostics_service.dart';
import 'password_service.dart';

/// نوع كود الاستعادة الذي نجح التحقق منه.
enum RecoveryCodeKind { variable, main }

/// أكواد الاستعادة وبوابة أدوات المطور.
///
/// كودان لاستعادة كلمة مرور المالك، بلا بريد ولا رسائل ولا أسئلة أمان
/// ولا كود رئيسي مدمج — البصمات (Argon2id) فقط في جدول `security_codes`:
/// - الكود المتغيّر: يولّده البرنامج عند الإعداد، يُعرض مرة واحدة فقط،
///   يُستخدم مرة واحدة ثم يموت ويُصدر كود جديد يُعرض مرة واحدة.
/// - الكود الرئيسي: يكتبه المالك مرة عند الإعداد (أو لاحقًا من
///   الإعدادات ← الأمان)، ويبقى صالحًا بعد كل استخدام.
/// محاولات الاستعادة الخاطئة تشترك في قفل واحد: 5 محاولات تقفل
/// الاستعادة 15 دقيقة، وكل محاولة مسجّلة في سجل التدقيق.
///
/// بوابة أدوات المطور: كود الدعوة بصمته ثابتة في المصدر هنا فقط،
/// ويُقفل بعد 5 محاولات خاطئة 15 دقيقة (حالة القفل في الجدول نفسه،
/// والبصمة لا تُخزَّن في قاعدة البيانات أبدًا).
class RecoveryService {
  RecoveryService({
    required AppDatabase appDatabase,
    required PasswordService passwordService,
    required AuditService audit,
    required DiagnosticsService diagnostics,
    String inviteCodeHash = defaultInviteCodeHash,
  })  : _appDatabase = appDatabase,
        _passwordService = passwordService,
        _audit = audit,
        _diagnostics = diagnostics,
        _inviteCodeHash = inviteCodeHash;

  final AppDatabase _appDatabase;
  final PasswordService _passwordService;
  final AuditService _audit;
  final DiagnosticsService _diagnostics;
  final String _inviteCodeHash;

  Database get _db => _appDatabase.database;

  /// بصمة Argon2id لكود دعوة أدوات المطور — الثابت الوحيد من نوعه
  /// في المصدر. النص الصريح للكود لم يُسلَّم هنا أبدًا ولا يُكتب
  /// ولا يُسجَّل ولا يُخمَّن في أي مكان.
  static const String defaultInviteCodeHash =
      r'$argon2id$v=19$m=19456,t=2,p=1$r251dk3alB4CcpvCRjPh7w==$qu6tVO12y4XSne1kC0nhUMdtGMrwoM6VmzkNqwzCsmg=';

  static const String _variableKind = 'variable_recovery';
  static const String _mainKind = 'main_recovery';
  static const String _recoveryLockoutKind = 'recovery_lockout';
  static const String _devInviteKind = 'dev_invite';

  /// حروف الكود المتغيّر — أبجدية إنجليزية كبيرة وأرقام بلا حروف
  /// ملتبسة (لا 0/O ولا 1/I/L) حتى يُنسخ بالعين دون خطأ.
  static const String _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  /// صيغة الكود المتغيّر: 4 مجموعات من 4 حروف، مفصولة بشرطات،
  /// مثال: `K7M2-Q9XD-4F8H-T3P6` — 16 حرفًا من أبجدية 32 حرفًا
  /// (80 بت من العشوائية).
  static String generateVariableCode([Random? random]) {
    final source = random ?? Random.secure();
    final chars = List<String>.generate(
      16,
      (_) => _codeAlphabet[source.nextInt(_codeAlphabet.length)],
    );
    return <String>[
      chars.sublist(0, 4).join(),
      chars.sublist(4, 8).join(),
      chars.sublist(8, 12).join(),
      chars.sublist(12, 16).join(),
    ].join('-');
  }

  /// توحيد كود مُدخل للمقارنة: أحرف كبيرة بلا شرطات أو فراغات.
  /// تُطبَّق عند التخزين وعند التحقق معًا، فيقبل الكود بأي شكل كتابة.
  static String normalizeCode(String code) =>
      code.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  /// أقصر كود رئيسي مقبول — نفس حد كلمة المرور الأدنى.
  static const int minMainCodeLength = AppConstants.minPasswordLength;

  Future<Map<String, Object?>> _row(String kind,
      {DatabaseExecutor? executor}) async {
    final rows = await (executor ?? _db).query(
      'security_codes',
      where: 'kind = ?',
      whereArgs: <Object?>[kind],
      limit: 1,
    );
    return rows.isEmpty ? <String, Object?>{} : rows.first;
  }

  Future<String?> _hashFor(String kind) async {
    final row = await _row(kind);
    return row['code_hash'] as String?;
  }

  Future<void> _upsert(
    String kind, {
    String? codeHash,
    int? failedAttempts,
    String? lockedUntil,
    bool clearLockout = false,
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? _db;
    final existing = await _row(kind, executor: executor);
    final now = DateTime.now().toIso8601String();
    final values = <String, Object?>{
      'kind': kind,
      'updated_at': now,
    };
    if (codeHash != null || existing.isEmpty) {
      values['code_hash'] = codeHash;
    }
    if (failedAttempts != null) {
      values['failed_attempts'] = failedAttempts;
    } else if (existing.isEmpty) {
      values['failed_attempts'] = 0;
    }
    if (clearLockout) {
      values['locked_until'] = null;
    } else if (lockedUntil != null) {
      values['locked_until'] = lockedUntil;
    }
    await db.insert(
      'security_codes',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// يخزّن بصمة كود متغيّر مولّد مسبقًا (الإعداد الأولي يولّد النص
  /// في الشاشة ويمرّر بصمته هنا داخل المعاملة).
  Future<void> storeVariableCodeHash(
    String hash, {
    DatabaseExecutor? executor,
  }) async =>
      _upsert(_variableKind, codeHash: hash, executor: executor);

  /// يخزّن بصمة كود رئيسي مولّد مسبقًا (الإعداد الأولي).
  Future<void> storeMainCodeHash(
    String hash, {
    DatabaseExecutor? executor,
  }) async =>
      _upsert(_mainKind, codeHash: hash, executor: executor);

  /// يولّد كودًا متغيّرًا جديدًا ويحفظ بصمته — القديم يموت فورًا.
  /// يرجع النص الصريح مرة واحدة؛ على المتصل عرضه فورًا وعدم تخزينه.
  Future<String> issueVariableCode({DatabaseExecutor? executor}) async {
    final code = generateVariableCode();
    final hash = await _passwordService.hash(normalizeCode(code));
    await storeVariableCodeHash(hash, executor: executor);
    return code;
  }

  /// يدوّر الكود المتغيّر من الإعدادات — القديم يموت فورًا.
  Future<String> rotateVariableCode() async {
    final code = await issueVariableCode();
    await _audit.record(
      action: 'تدوير كود الاستعادة',
      details: 'تم إصدار كود استعادة متغيّر جديد؛ القديم أُلغي',
    );
    return code;
  }

  /// يستهلك الكود المتغيّر بعد نجاح الاستعادة: يصدر كودًا جديدًا
  /// ويعيده لعرضه مرة واحدة.
  Future<String> consumeVariableCode() async {
    final code = await issueVariableCode();
    await _audit.record(
      action: 'استهلاك كود استعادة متغيّر',
      details: 'استُخدم الكود المتغيّر في استعادة؛ أُصدر كود جديد',
    );
    return code;
  }

  /// يحفظ/يغيّر الكود الرئيسي — النص يُطبَّع ثم يُشفَّر، ولا يُحفظ
  /// صريحًا أبدًا.
  Future<void> setMainCode(String code) async {
    final normalized = normalizeCode(code);
    if (normalized.length < minMainCodeLength) {
      throw ArgumentError(
        'الكود الرئيسي يجب ألا يقل عن $minMainCodeLength أحرف أو أرقام',
      );
    }
    final hash = await _passwordService.hash(normalized);
    await _upsert(_mainKind, codeHash: hash);
    await _audit.record(
      action: 'تعيين الكود الرئيسي للاستعادة',
      details: 'تم حفظ بصمة الكود الرئيسي',
    );
  }

  Future<bool> hasVariableCode() async =>
      (await _hashFor(_variableKind)) != null;

  Future<bool> hasMainCode() async => (await _hashFor(_mainKind)) != null;

  /// هل الاستعادة مقفلة الآن بعد 5 محاولات فاشلة؟
  Future<bool> isRecoveryLocked() async {
    final row = await _row(_recoveryLockoutKind);
    final lockedUntil = row['locked_until'] as String?;
    if (lockedUntil == null) {
      return false;
    }
    final until = DateTime.tryParse(lockedUntil);
    return until != null && until.isAfter(DateTime.now());
  }

  /// يتحقق من كود استعادة (متغيّر أو رئيسي) — لا يستهلك الكود؛
  /// الاستهلاك يتم عند إتمام تغيير كلمة المرور. محاولة خاطئة
  /// تُسجَّل في القفل المشترك وفي التدقيق.
  Future<RecoveryCodeKind?> verifyRecoveryCode(String code) async {
    final normalized = normalizeCode(code);
    if (normalized.isEmpty) {
      return null;
    }
    if (await isRecoveryLocked()) {
      await _audit.record(
        action: 'محاولة استعادة كلمة مرور',
        details: 'محاولة أثناء قفل الاستعادة',
      );
      return null;
    }
    final variableHash = await _hashFor(_variableKind);
    if (variableHash != null &&
        await _passwordService.verify(normalized, variableHash)) {
      await _resetRecoveryLockout();
      await _audit.record(
        action: 'محاولة استعادة كلمة مرور',
        details: 'تحقق صحيح بالكود المتغيّر',
      );
      return RecoveryCodeKind.variable;
    }
    final mainHash = await _hashFor(_mainKind);
    if (mainHash != null &&
        await _passwordService.verify(normalized, mainHash)) {
      await _resetRecoveryLockout();
      await _audit.record(
        action: 'محاولة استعادة كلمة مرور',
        details: 'تحقق صحيح بالكود الرئيسي',
      );
      return RecoveryCodeKind.main;
    }
    await _registerRecoveryFailure();
    return null;
  }

  Future<void> _resetRecoveryLockout() async {
    await _upsert(
      _recoveryLockoutKind,
      failedAttempts: 0,
      clearLockout: true,
    );
  }

  Future<void> _registerRecoveryFailure() async {
    final row = await _row(_recoveryLockoutKind);
    final attempts = (row['failed_attempts'] as int? ?? 0) + 1;
    String? lockedUntil;
    if (attempts >= AppConstants.maxFailedAttempts) {
      lockedUntil =
          DateTime.now().add(AppConstants.lockoutDuration).toIso8601String();
    }
    await _upsert(
      _recoveryLockoutKind,
      failedAttempts: attempts,
      lockedUntil: lockedUntil,
    );
    await _audit.record(
      action: 'محاولة استعادة كلمة مرور فاشلة',
      details: lockedUntil == null
          ? 'كود استعادة غير صحيح'
          : 'كود استعادة غير صحيح — قُفلت الاستعادة 15 دقيقة بعد 5 محاولات',
    );
    await _diagnostics.log(
      level: DiagnosticsLevel.warning,
      category: 'security',
      message: 'محاولة استعادة كلمة مرور بكود غير صحيح',
    );
  }

  /// هل بوابة أدوات المطور مقفلة الآن بعد 5 محاولات خاطئة؟
  Future<bool> isDevInviteLocked() async {
    final row = await _row(_devInviteKind);
    final lockedUntil = row['locked_until'] as String?;
    if (lockedUntil == null) {
      return false;
    }
    final until = DateTime.tryParse(lockedUntil);
    return until != null && until.isAfter(DateTime.now());
  }

  /// يتحقق من كود دعوة أدوات المطور مقابل البصمة الثابتة في المصدر.
  /// الكود يُقارن كما كُتب (بلا توحيد) بعد إزالة الفراغات الطرفية.
  Future<bool> verifyDevInvite(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (await isDevInviteLocked()) {
      await _audit.record(
        action: 'محاولة فتح أدوات المطور',
        details: 'محاولة أثناء قفل بوابة الدعوة',
      );
      return false;
    }
    final valid = await _passwordService.verify(trimmed, _inviteCodeHash);
    if (valid) {
      await _upsert(
        _devInviteKind,
        failedAttempts: 0,
        clearLockout: true,
      );
      await _audit.record(
        action: 'فتح أدوات المطور',
        details: 'تم التحقق من كود الدعوة',
      );
      return true;
    }
    final row = await _row(_devInviteKind);
    final attempts = (row['failed_attempts'] as int? ?? 0) + 1;
    String? lockedUntil;
    if (attempts >= AppConstants.maxFailedAttempts) {
      lockedUntil =
          DateTime.now().add(AppConstants.lockoutDuration).toIso8601String();
    }
    await _upsert(
      _devInviteKind,
      failedAttempts: attempts,
      lockedUntil: lockedUntil,
    );
    await _audit.record(
      action: 'محاولة فتح أدوات المطور فاشلة',
      details: lockedUntil == null
          ? 'كود دعوة غير صحيح'
          : 'كود دعوة غير صحيح — قُفلت البوابة 15 دقيقة بعد 5 محاولات',
    );
    await _diagnostics.log(
      level: DiagnosticsLevel.warning,
      category: 'security',
      message: 'محاولة فتح أدوات المطور بكود دعوة غير صحيح',
    );
    return false;
  }
}
