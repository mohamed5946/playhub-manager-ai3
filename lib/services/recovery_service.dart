import 'dart:math';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/audit.dart';
import '../data/database.dart';
import 'auth_service.dart';
import 'password_service.dart';

/// نوع كود الاستعادة الذي نجح التحقق منه.
enum RecoveryCodeKind { variable, main }

/// أكواد استعادة كلمة مرور المالك، بلا بريد ولا رسائل ولا أسئلة أمان —
/// البصمات (Argon2id) فقط في جدول `security_codes` (v1.3.3):
/// - الكود المتغيّر: يولّده البرنامج عند الإعداد، يُعرض مرة واحدة فقط،
///   يُستخدم مرة واحدة ثم يموت ويُصدر كود جديد يُعرض مرة واحدة.
/// - الكود الرئيسي: يكتبه المالك مرة عند الإعداد، ويبقى صالحًا بعد كل استخدام.
/// محاولات الاستعادة الخاطئة تشترك في قفل واحد: 5 محاولات تقفل
/// الاستعادة 15 دقيقة، وكل محاولة مسجّلة في سجل التدقيق.
class RecoveryService {
  static const String _variableKind = 'variable_recovery';
  static const String _mainKind = 'main_recovery';
  static const String _recoveryLockoutKind = 'recovery_lockout';

  /// حروف الكود المتغيّر — أبجدية إنجليزية كبيرة وأرقام بلا حروف
  /// ملتبسة (لا 0/O ولا 1/I/L) حتى يُنسخ بالعين دون خطأ.
  static const String _codeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  /// أقصر كود رئيسي مقبول.
  static const int minMainCodeLength = 8;

  /// محاولات خاطئة قبل القفل، ومدة القفل.
  static const int maxFailedAttempts = 5;
  static const Duration lockoutDuration = Duration(minutes: 15);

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

  static Future<Map<String, Object?>> _row(String kind, {DatabaseExecutor? executor}) async {
    final rows = await (executor ?? AppDb.db).query(
      'security_codes',
      where: 'kind = ?',
      whereArgs: <Object?>[kind],
      limit: 1,
    );
    return rows.isEmpty ? <String, Object?>{} : rows.first;
  }

  static Future<String?> _hashFor(String kind) async {
    final row = await _row(kind);
    return row['code_hash'] as String?;
  }

  static Future<void> _upsert(
    String kind, {
    String? codeHash,
    int? failedAttempts,
    String? lockedUntil,
    bool clearLockout = false,
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? AppDb.db;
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
  /// في الشاشة ويمرّر بصمته هنا).
  static Future<void> storeVariableCodeHash(String hash, {DatabaseExecutor? executor}) =>
      _upsert(_variableKind, codeHash: hash, executor: executor);

  /// يخزّن بصمة كود رئيسي (الإعداد الأولي).
  static Future<void> storeMainCodeHash(String hash, {DatabaseExecutor? executor}) =>
      _upsert(_mainKind, codeHash: hash, executor: executor);

  /// يولّد كودًا متغيّرًا جديدًا ويحفظ بصمته — القديم يموت فورًا.
  /// يرجع النص الصريح مرة واحدة؛ على المتصل عرضه فورًا وعدم تخزينه.
  static Future<String> issueVariableCode({DatabaseExecutor? executor}) async {
    final code = generateVariableCode();
    final hash = await PasswordService.hash(normalizeCode(code));
    await storeVariableCodeHash(hash, executor: executor);
    return code;
  }

  /// يستهلك الكود المتغيّر بعد نجاح الاستعادة: يصدر كودًا جديدًا
  /// ويعيده لعرضه مرة واحدة.
  static Future<String> consumeVariableCode() async {
    final code = await issueVariableCode();
    await Audit.log('استهلاك كود استعادة متغيّر', after: {'detail': 'استُخدم الكود المتغيّر في استعادة؛ أُصدر كود جديد'});
    return code;
  }

  /// يحفظ/يغيّر الكود الرئيسي — النص يُطبَّع ثم يُشفَّر، ولا يُحفظ
  /// صريحًا أبدًا.
  static Future<void> setMainCode(String code) async {
    final normalized = normalizeCode(code);
    if (normalized.length < minMainCodeLength) {
      throw ArgumentError('الكود الرئيسي يجب ألا يقل عن $minMainCodeLength أحرف أو أرقام');
    }
    final hash = await PasswordService.hash(normalized);
    await _upsert(_mainKind, codeHash: hash);
    await Audit.log('تعيين الكود الرئيسي للاستعادة');
  }

  static Future<bool> hasVariableCode() async => (await _hashFor(_variableKind)) != null;

  static Future<bool> hasMainCode() async => (await _hashFor(_mainKind)) != null;

  /// هل الاستعادة مقفلة الآن بعد 5 محاولات فاشلة؟
  static Future<bool> isRecoveryLocked() async {
    final row = await _row(_recoveryLockoutKind);
    final lockedUntil = row['locked_until'] as String?;
    if (lockedUntil == null) return false;
    final until = DateTime.tryParse(lockedUntil);
    return until != null && until.isAfter(DateTime.now());
  }

  /// يتحقق من كود استعادة (متغيّر أو رئيسي) — لا يستهلك الكود؛
  /// الاستهلاك يتم عند إتمام تغيير كلمة المرور. محاولة خاطئة
  /// تُسجَّل في القفل المشترك وفي التدقيق.
  static Future<RecoveryCodeKind?> verifyRecoveryCode(String code) async {
    final normalized = normalizeCode(code);
    if (normalized.isEmpty) return null;
    if (await isRecoveryLocked()) {
      await Audit.log('محاولة استعادة كلمة مرور', after: {'detail': 'محاولة أثناء قفل الاستعادة'});
      return null;
    }
    final variableHash = await _hashFor(_variableKind);
    if (variableHash != null && await PasswordService.verify(normalized, variableHash)) {
      await _resetRecoveryLockout();
      await Audit.log('محاولة استعادة كلمة مرور', after: {'detail': 'تحقق صحيح بالكود المتغيّر'});
      return RecoveryCodeKind.variable;
    }
    final mainHash = await _hashFor(_mainKind);
    if (mainHash != null && await PasswordService.verify(normalized, mainHash)) {
      await _resetRecoveryLockout();
      await Audit.log('محاولة استعادة كلمة مرور', after: {'detail': 'تحقق صحيح بالكود الرئيسي'});
      return RecoveryCodeKind.main;
    }
    await _registerRecoveryFailure();
    return null;
  }

  static Future<void> _resetRecoveryLockout() async {
    await _upsert(_recoveryLockoutKind, failedAttempts: 0, clearLockout: true);
  }

  static Future<void> _registerRecoveryFailure() async {
    final row = await _row(_recoveryLockoutKind);
    final attempts = (row['failed_attempts'] as int? ?? 0) + 1;
    String? lockedUntil;
    if (attempts >= maxFailedAttempts) {
      lockedUntil = DateTime.now().add(lockoutDuration).toIso8601String();
    }
    await _upsert(_recoveryLockoutKind, failedAttempts: attempts, lockedUntil: lockedUntil);
    await Audit.log(
      'محاولة استعادة كلمة مرور فاشلة',
      after: {
        'detail': lockedUntil == null
            ? 'كود استعادة غير صحيح'
            : 'كود استعادة غير صحيح — قُفلت الاستعادة 15 دقيقة بعد 5 محاولات',
      },
    );
    await Diag.warn('security', 'محاولة استعادة كلمة مرور بكود غير صحيح');
  }

  /// إتمام الاستعادة بعد التحقق من الكود: يغيّر كلمة مرور المالك،
  /// وإن كان الكود متغيّرًا يستهلكه ويرجع الكود الجديد لعرضه مرة واحدة.
  static Future<String?> completeRecovery({required RecoveryCodeKind kind, required String newPassword}) async {
    await resetOwnerPassword(newPassword);
    if (kind == RecoveryCodeKind.variable) {
      return consumeVariableCode();
    }
    return null;
  }

  /// إعادة تعيين كلمة مرور المالك: حساب الدخول بدور الأدمن + مفتاح
  /// الإعدادات (الاثنان يُضبطان معًا عند الإعداد الأولي، فيبقيان متزامنين).
  static Future<void> resetOwnerPassword(String newPassword) async {
    final rows = await AppDb.db.query('users', where: "role = 'admin'", orderBy: 'id', limit: 1);
    if (rows.isEmpty) throw Exception('لا يوجد حساب أدمن لاستعادة كلمته');
    final id = rows.first['id'] as int;
    await AuthService.changePassword(id, newPassword);
    await AuthService.setAdminPassword(newPassword);
    await Audit.log('استعادة كلمة مرور المالك', entity: 'user:$id');
  }
}
