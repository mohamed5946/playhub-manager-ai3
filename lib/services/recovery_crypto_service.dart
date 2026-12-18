import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';
import 'recovery_crypto_config.dart';

/// نسخة مشفرة من كلمة مرور المالك لاستعادتها بالمفتاح الخاص
/// (v1.3.7 — بند 10): تشفير غير متماثل بالمفتاح العام الفعّال،
/// وفك التشفير في برنامج منفصل أوفلاين (playhub-decryptor)
/// بالمفتاح الخاص عند صاحب البرنامج.
///
/// المفتاح الفعّال: الملصوق في صفحة Developer المستقلة إن وُجد
/// وصالح، وإلا المضمّن في [kOwnerRecoveryPublicKeyBase64] قيمةً
/// افتراضية. تغيير/مسح الملصوق لا يمس أي نسخة مشفرة محفوظة —
/// النسخة القديمة تفضل كما هي، والمفتاح الجديد يسري من أول إنشاء/
/// تغيير لكلمة المرور بعده.
///
/// الخوارزمية: X25519 (مفتاح مؤقت جديد لكل عملية) ← سر مشترك ←
/// HKDF-SHA256 ← AES-256-GCM. الدخول نفسه لا يتغير: بصمات كلمات
/// المرور وأكواد الاستعادة كما هي، والنسخة المشفرة للاستعادة فقط،
/// وتُكتب فقط عند إنشاء/تغيير كلمة مرور المالك. كلمة مرور قديمة
/// محفوظة ببصمة فقط لا يمكن استرجاعها — النسخة المشفرة تبدأ من
/// أول إنشاء/تغيير بعد تضمين المفتاح العام.
///
/// صيغة النص المشفر (قابلة للنسخ سطرًا واحدًا):
/// `PHR1.x25519-hkdf-sha256-aes256gcm.<ephemeral>.<nonce>.<ciphertext>`
/// - `PHR1`: إصدار الصيغة.
/// - `x25519-hkdf-sha256-aes256gcm`: الخوارزميات.
/// - `ephemeral`: المفتاح العام المؤقت (32 بايت، Base64URL بلا حشو).
/// - `nonce`: ‏12 بايت عشوائية لـ AES-GCM (Base64URL بلا حشو).
/// - `ciphertext`: النص المشفر ملحوقًا بوسم GCM ‏(16 بايت).
/// رأس الصيغة (`PHR1.x25519-hkdf-sha256-aes256gcm`) يدخل بيانات
/// مصادقة إضافية (AAD)، وملح HKDF هو ephemeral‖recipientPublic،
/// وinfo ثابتة `playhub-recovery-v1` — أي تعديل في النص يفشل فكّه.
class RecoveryCryptoService {
  static const String formatVersion = 'PHR1';
  static const String algorithmId = 'x25519-hkdf-sha256-aes256gcm';
  static const String _hkdfInfo = 'playhub-recovery-v1';

  /// مفتاح الإعدادات المحلية (SQLite/settings) للمفتاح العام الملصوق
  /// في صفحة Developer المستقلة. فارغ = لا ملصوق، فيسري المضمّن الافتراضي.
  static const String pastedKeySettingsKey = 'owner_recovery_public_key';

  /// بادئتا ملفي التصدير من برنامج فك التشفير المنفصل.
  static const String publicKeyPrefix = 'PHR-PUBLIC-1:';
  static const String _privateKeyPrefix = 'PHR-PRIVATE-1:';

  /// هل يوجد مفتاح عام فعّال صالح الشكل؟ (32 بايت Base64)
  static bool get hasPublicKey =>
      _parsePublicKey(effectivePublicKeyBase64) != null;

  /// الملصوق المحفوظ بعد التحقق وتوحيد الصيغة، أو null إن لم
  /// يُلصق شيء أو كان المحفوظ تالفًا (حينها يسري المضمّن).
  static String? get pastedPublicKeyBase64 =>
      parsePublicKeyInput(Settings.get(pastedKeySettingsKey)).key;

  /// هل المحفوظ في الإعدادات نص غير فارغ لكنه غير صالح؟ (عبث/تلف
  /// في القاعدة) — الواجهة تنبّه، والتشفير يرجع للمضمّن بأمان.
  static bool get pastedKeyIsInvalid =>
      Settings.get(pastedKeySettingsKey).trim().isNotEmpty &&
      pastedPublicKeyBase64 == null;

  /// هل المفتاح الفعّال هو الملصوق (لا المضمّن الافتراضي)؟
  static bool get usesPastedPublicKey => pastedPublicKeyBase64 != null;

  /// المفتاح العام الفعّال لكل مواضع التشفير: الملصوق يقدّم على
  /// المضمّن في [kOwnerRecoveryPublicKeyBase64].
  static String get effectivePublicKeyBase64 =>
      pastedPublicKeyBase64 ?? kOwnerRecoveryPublicKeyBase64;

  /// بصمة قصيرة للعرض والتدقيق (أول 8 أحرف) — تميّز المفتاح من
  /// غير عرض نصه كله في كل مكان. المفتاح عام، لا سر فيه.
  static String fingerprint(String base64Key) {
    final k = base64Key.trim();
    return k.length <= 8 ? k : '${k.substring(0, 8)}…';
  }

  /// تحقق صيغة مفتاح عام ملصوق وتوحيدها. يقبل: سطر Base64 خامًا
  /// (32 بايت X25519)، أو سطر التصدير `PHR-PUBLIC-1:…`، أو محتوى
  /// ملف التصدير كله بسطور تعليقه (#). يرفض المفتاح الخاص صراحة.
  /// يرجع المفتاح الموحّد (Base64 قياسي بحشو) أو رسالة خطأ واضحة.
  static ({String? key, String? error}) parsePublicKeyInput(String input) {
    String? candidate;
    for (final line in input.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      if (trimmed.startsWith(_privateKeyPrefix)) {
        return (
          key: null,
          error:
              'ده المفتاح الخاص — لا تلصقه هنا أبدًا. المطلوب المفتاح العام فقط (PHR-PUBLIC-1).',
        );
      }
      candidate = trimmed.startsWith(publicKeyPrefix)
          ? trimmed.substring(publicKeyPrefix.length).trim()
          : trimmed;
      break;
    }
    if (candidate == null || candidate.isEmpty) {
      return (key: null, error: 'الصق المفتاح العام أولًا.');
    }
    // فراغات داخلية من النسخ لا معنى لها؛ وما عداها يجب أن يكون
    // أحرف Base64 فقط (قياسي أو URL-safe، بحشو أو من غيره).
    final compact = candidate.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^[A-Za-z0-9+/=_-]+$').hasMatch(compact)) {
      return (
        key: null,
        error: 'الصيغة غلط: المفتاح العام سطر Base64 واحد من غير رموز زيادة.'
      );
    }
    final List<int> bytes;
    try {
      bytes = base64Decode(
          base64.normalize(compact.replaceAll('-', '+').replaceAll('_', '/')));
    } catch (_) {
      return (key: null, error: 'الصيغة غلط: النص الملصوق مش Base64 سليم.');
    }
    if (bytes.length != 32) {
      return (
        key: null,
        error:
            'الطول غلط: المفتاح العام X25519 لازم يكون 32 بايت، والملصوق ${bytes.length} بايت.',
      );
    }
    // صيغة موحّدة واحدة للمحفوظ مهما كانت صيغة اللصق.
    return (key: base64Encode(bytes), error: null);
  }

  /// حفظ مفتاح عام ملصوق في إعدادات البرنامج المحلية بعد التحقق.
  /// يرجع رسالة الخطأ عند الرفض (ولا يُحفظ شيء)، أو null عند
  /// النجاح. لا يمس النسخة المشفرة المحفوظة — تفضل كما هي حتى
  /// تغيير كلمة المرور التالي.
  static Future<String?> savePastedPublicKey(String input) async {
    final parsed = parsePublicKeyInput(input);
    if (parsed.key == null) return parsed.error;
    final before = pastedPublicKeyBase64;
    await Settings.set(pastedKeySettingsKey, parsed.key!);
    await Audit.log(
      before == null
          ? 'لصق مفتاح عام لاستعادة كلمة المرور'
          : 'استبدال المفتاح العام لاستعادة كلمة المرور',
      entity: 'settings',
      before: before == null ? null : {'key': fingerprint(before)},
      after: {'key': fingerprint(parsed.key!)},
    );
    return null;
  }

  /// مسح الملصوق والرجوع للمفتاح المضمّن الافتراضي. النسخة
  /// المشفرة المحفوظة لا تُمس.
  static Future<void> clearPastedPublicKey() async {
    final before = pastedPublicKeyBase64;
    await Settings.set(pastedKeySettingsKey, '');
    await Audit.log(
      'مسح المفتاح العام الملصوق لاستعادة كلمة المرور (رجوع للمضمّن)',
      entity: 'settings',
      before: before == null ? null : {'key': fingerprint(before)},
    );
  }

  static List<int>? _parsePublicKey(String base64Key) {
    final parsed = parsePublicKeyInput(base64Key);
    if (parsed.key == null) return null;
    return base64Decode(parsed.key!);
  }

  static String _b64url(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  /// يشفّر كلمة مرور بالمفتاح العام الفعّال — الملصوق إن وُجد
  /// وإلا المضمّن (أو بمفتاح يُمرَّر للاختبارات). يرجع null إن لم
  /// يوجد مفتاح عام صالح — لا استثناء، حتى لا يتعطل إنشاء الحساب
  /// أبدًا بسبب غياب المفتاح.
  static Future<String?> encryptPassword(String password,
      {String? publicKeyBase64}) async {
    final recipientBytes =
        _parsePublicKey(publicKeyBase64 ?? effectivePublicKeyBase64);
    if (recipientBytes == null) return null;

    final x25519 = X25519();
    final ephemeral = await x25519.newKeyPair();
    final ephemeralPublic = await ephemeral.extractPublicKey();
    final shared = await x25519.sharedSecretKey(
      keyPair: ephemeral,
      remotePublicKey:
          SimplePublicKey(recipientBytes, type: KeyPairType.x25519),
    );
    final aesKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: shared,
      nonce: <int>[...ephemeralPublic.bytes, ...recipientBytes],
      info: utf8.encode(_hkdfInfo),
    );
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(password),
      secretKey: aesKey,
      aad: utf8.encode('$formatVersion.$algorithmId'),
    );
    return <String>[
      formatVersion,
      algorithmId,
      _b64url(ephemeralPublic.bytes),
      _b64url(box.nonce),
      _b64url(<int>[...box.cipherText, ...box.mac.bytes]),
    ].join('.');
  }

  /// بصمة المفتاح العام المستخدم في نسخة محفوظة (SHA-256 لبايتاته)
  /// — بها نعرف هل النسخة متغطية بالمفتاح الفعّال الحالي أم بمفتاح
  /// سابق، من غير حفظ المفتاح نفسه مع كل نسخة.
  static String? keyFingerprintOf(String base64Key) {
    final bytes = _parsePublicKey(base64Key);
    return bytes == null ? null : crypto.sha256.convert(bytes).toString();
  }

  /// علامة نسخة كلمة المرور: SHA-256 لهاشها المحفوظ. تتغير مع أي
  /// تغيير كلمة مرور، فلا تُحسب نسخة قديمة تغطيةً لكلمة جديدة.
  static String passwordMarkerOf(String storedHash) =>
      crypto.sha256.convert(utf8.encode(storedHash)).toString();

  static Future<String?> _userPasswordMarker(int userId) async {
    final rows = await AppDb.db.query('users',
        columns: ['password_hash'],
        where: 'id = ?',
        whereArgs: [userId],
        limit: 1);
    if (rows.isEmpty) return null;
    return passwordMarkerOf(rows.first['password_hash'] as String);
  }

  /// يحفظ/يحدّث النسخة المشفرة لكلمة مرور أي مستخدم بعينه.
  /// تُستدعى عند إنشاء الحساب/تغيير كلمته/تفعيل مفتاح مع تأكيد
  /// الباسورد. بلا مفتاح فعّال صالح: تُزال نسخة هذا الحساب فقط
  /// (كلمة تغيّرت ونسختها القديمة لم تعد سارية) ويرجع false.
  /// لا يرمي استثناء أبدًا. `publicKeyBase64` للاختبارات فقط.
  static Future<bool> storeEncryptedForUser(int userId, String password,
      {String? publicKeyBase64}) async {
    try {
      final key = publicKeyBase64 ?? effectivePublicKeyBase64;
      final ciphertext = await encryptPassword(password, publicKeyBase64: key);
      if (ciphertext == null) {
        await AppDb.db.delete('owner_password_recovery',
            where: 'user_id = ?', whereArgs: [userId]);
        return false;
      }
      await AppDb.db.insert(
        'owner_password_recovery',
        {
          'user_id': userId,
          'ciphertext': ciphertext,
          'updated_at': DateTime.now().toIso8601String(),
          'key_fingerprint': keyFingerprintOf(key),
          'password_marker': await _userPasswordMarker(userId),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return true;
    } catch (e) {
      await Diag.warn(
          'security', 'تعذّر حفظ النسخة المشفرة من كلمة مرور المستخدم: $e');
      return false;
    }
  }

  /// تغطية تلقائية عند دخول ناجح: لو الحساب مالوش نسخة، أو نسخته
  /// بمفتاح سابق، أو لكلمة مرور سابقة — تُعمل نسخة بالمفتاح
  /// الفعّال من الباسورد المدخَل. لو متغطي بالمفتاح الحالي وكلمته
  /// الحالية لا يُلمس شيء (لا تكرار كل دخول). يرجع true لو عمل
  /// نسخة جديدة. لا يرمي استثناء أبدًا — لا يعطّل الدخول.
  static Future<bool> ensureCoveredForUser(int userId, String password) async {
    try {
      if (!hasPublicKey) return false;
      final rows = await AppDb.db.query('owner_password_recovery',
          where: 'user_id = ?', whereArgs: [userId], limit: 1);
      if (rows.isNotEmpty &&
          rows.first['key_fingerprint'] ==
              keyFingerprintOf(effectivePublicKeyBase64) &&
          rows.first['password_marker'] == await _userPasswordMarker(userId)) {
        return false;
      }
      return storeEncryptedForUser(userId, password);
    } catch (e) {
      await Diag.warn(
          'security', 'تعذّرت التغطية التلقائية لاستعادة كلمة المرور: $e');
      return false;
    }
  }

  /// النسخة المشفرة لمفتاح الإعدادات القديم (admin_hash) — صف
  /// user_id فارغ، وهو أيضًا مكان النسخ المحفوظة قبل تتبع
  /// الحسابات. بلا مفتاح فعّال: تُزال نسخة مفتاح الإعدادات فقط.
  /// `publicKeyBase64` للاختبارات فقط.
  static Future<bool> storeEncryptedOwnerPassword(String password,
      {String? publicKeyBase64}) async {
    try {
      final key = publicKeyBase64 ?? effectivePublicKeyBase64;
      final ciphertext = await encryptPassword(password, publicKeyBase64: key);
      await AppDb.db
          .delete('owner_password_recovery', where: 'user_id IS NULL');
      if (ciphertext == null) return false;
      await AppDb.db.insert('owner_password_recovery', {
        'user_id': null,
        'ciphertext': ciphertext,
        'updated_at': DateTime.now().toIso8601String(),
        'key_fingerprint': keyFingerprintOf(key),
        'password_marker': Settings.has('admin_hash')
            ? passwordMarkerOf(Settings.get('admin_hash'))
            : null,
      });
      return true;
    } catch (e) {
      await Diag.warn(
          'security', 'تعذّر حفظ النسخة المشفرة من كلمة مرور المالك: $e');
      return false;
    }
  }

  /// حالة تغطية كل المستخدمين بالمفتاح الفعّال الحالي — للعرض في
  /// صفحة Developer المستقلة. لا تحمل أي نص مشفر ولا كلمة مرور.
  static Future<List<RecoveryCoverage>> coverage() async {
    final users = await AppDb.db.query('users',
        columns: ['id', 'username', 'role', 'active', 'password_hash'],
        orderBy: 'id');
    final copies = await AppDb.db.query('owner_password_recovery',
        columns: [
          'user_id',
          'updated_at',
          'key_fingerprint',
          'password_marker'
        ],
        where: 'user_id IS NOT NULL');
    final byUser = {for (final c in copies) c['user_id'] as int: c};
    final currentFingerprint = keyFingerprintOf(effectivePublicKeyBase64);
    return [
      for (final a in users)
        () {
          final copy = byUser[a['id'] as int];
          final covered = copy != null &&
              currentFingerprint != null &&
              copy['key_fingerprint'] == currentFingerprint &&
              copy['password_marker'] ==
                  passwordMarkerOf(a['password_hash'] as String);
          return RecoveryCoverage(
            userId: a['id'] as int,
            username: a['username'] as String,
            role: a['role'] as String,
            active: (a['active'] as int) == 1,
            hasCopy: copy != null,
            coveredByCurrentKey: covered,
            updatedAt: copy?['updated_at'] as String?,
          );
        }(),
    ];
  }

  /// هل توجد نسخة قديمة/لمفتاح الإعدادات (user_id فارغ) ومتى؟
  /// للعرض فقط — النص نفسه لا يُجلب إلا بعد تأكيد باسورد الأدمن.
  static Future<({bool exists, String updatedAt})> legacyCopyInfo() async {
    try {
      final rows = await AppDb.db.query('owner_password_recovery',
          columns: ['updated_at'], where: 'user_id IS NULL', limit: 1);
      if (rows.isEmpty) return (exists: false, updatedAt: '');
      return (
        exists: true,
        updatedAt: (rows.first['updated_at'] as String?) ?? ''
      );
    } catch (_) {
      return (exists: false, updatedAt: '');
    }
  }

  /// النص المشفر لحساب بعينه — يُجلب فقط لحظة النسخ بعد تأكيد
  /// باسورد أدمن في الواجهة، ولا يدخل أي قائمة عرض عادية.
  static Future<String?> ciphertextForUser(int userId) async {
    final rows = await AppDb.db.query('owner_password_recovery',
        columns: ['ciphertext'],
        where: 'user_id = ?',
        whereArgs: [userId],
        limit: 1);
    return rows.isEmpty ? null : rows.first['ciphertext'] as String;
  }

  /// النص المشفر القديم/لمفتاح الإعدادات — نفس قاعدة النسخ أعلاه.
  static Future<String?> legacyCiphertext() async {
    final rows = await AppDb.db.query('owner_password_recovery',
        columns: ['ciphertext'], where: 'user_id IS NULL', limit: 1);
    return rows.isEmpty ? null : rows.first['ciphertext'] as String;
  }

  /// أحدث نص مشفر محفوظ ووقته — للتوافق مع مواضع قديمة/اختبارات.
  /// الواجهة تنسخ لكل حساب على حدة بعد تأكيد الباسورد.
  static Future<({String ciphertext, String updatedAt})?>
      storedCiphertext() async {
    try {
      final rows = await AppDb.db.query('owner_password_recovery',
          orderBy: 'updated_at DESC, id DESC', limit: 1);
      if (rows.isEmpty) return null;
      return (
        ciphertext: rows.first['ciphertext'] as String,
        updatedAt: (rows.first['updated_at'] as String?) ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// حالة تغطية مستخدم واحد بالاستعادة بالمفتاحين (للعرض فقط).
class RecoveryCoverage {
  final int userId;
  final String username;
  final String role;
  final bool active;

  /// توجد نسخة مشفرة محفوظة لهذا الحساب (بأي مفتاح).
  final bool hasCopy;

  /// النسخة المحفوظة بالمفتاح الفعّال الحالي ولكلمة المرور الحالية.
  final bool coveredByCurrentKey;
  final String? updatedAt;

  const RecoveryCoverage({
    required this.userId,
    required this.username,
    required this.role,
    required this.active,
    required this.hasCopy,
    required this.coveredByCurrentKey,
    this.updatedAt,
  });
}
