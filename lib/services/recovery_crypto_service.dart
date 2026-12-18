import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/audit.dart' show Diag;
import '../data/database.dart';
import '../data/settings.dart';
import 'recovery_crypto_config.dart';

/// نسخة مشفرة من كلمة مرور كل مستخدم لاستعادتها بالمفكك.
/// التشفير دائمًا بالمفتاح العام الثابت المضمّن في
/// [kOwnerRecoveryPublicKeyBase64] — لا لصق ولا توليد ولا عبارة
/// سرية، بقرار محمد في 19 ديسمبر 2026. المفتاح الخاص المقابل
/// مضمّن في برنامج المفكك وحده.
///
/// الخوارزمية: X25519 بمفتاح مؤقت لكل عملية ← HKDF-SHA256 ←
/// AES-256-GCM. صيغة النص:
/// `PHR1.x25519-hkdf-sha256-aes256gcm.<ephemeral>.<nonce>.<ciphertext>`
class RecoveryCryptoService {
  static const String formatVersion = 'PHR1';
  static const String algorithmId = 'x25519-hkdf-sha256-aes256gcm';
  static const String _hkdfInfo = 'playhub-recovery-v1';

  /// المفتاح العام الثابت المضمّن هو مفتاح التشفير دائمًا.
  static bool get hasPublicKey =>
      _parsePublicKey(effectivePublicKeyBase64) != null;

  static String get effectivePublicKeyBase64 => kOwnerRecoveryPublicKeyBase64;

  /// بصمة قصيرة للعرض فقط.
  static String fingerprint(String base64Key) {
    final k = base64Key.trim();
    return k.length <= 8 ? k : '${k.substring(0, 8)}…';
  }

  static List<int>? _parsePublicKey(String base64Key) {
    try {
      final bytes = base64Decode(base64.normalize(base64Key.trim()));
      return bytes.length == 32 ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  static String _b64url(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  /// يشفّر كلمة مرور بالمفتاح العام الثابت المضمّن (أو بمفتاح
  /// يُمرَّر للاختبارات فقط). يرجع null إن لم يوجد مفتاح صالح.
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
  /// — بها نعرف هل النسخة متغطية بالمفتاح الثابت الحالي أم بمفتاح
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
  /// تُستدعى عند إنشاء الحساب/تغيير كلمته/تغطية يدوية مؤكدة. بلا مفتاح ثابت صالح: تُزال نسخة هذا الحساب فقط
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
  /// الحسابات. بلا مفتاح ثابت: تُزال نسخة مفتاح الإعدادات فقط.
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

  /// حالة تغطية كل المستخدمين بالمفتاح الثابت الحالي — للعرض في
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

  /// النسخة المحفوظة بالمفتاح الثابت الحالي ولكلمة المرور الحالية.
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
