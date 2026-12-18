import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/audit.dart';
import '../data/database.dart';
import 'recovery_crypto_config.dart';

/// نسخة مشفرة من كلمة مرور المالك لاستعادتها بالمفتاح الخاص
/// (v1.3.7 — بند 10): تشفير غير متماثل بمفتاح عام مضمّن في
/// [kOwnerRecoveryPublicKeyBase64]، وفك التشفير في برنامج منفصل
/// أوفلاين (playhub-decryptor) بالمفتاح الخاص عند صاحب البرنامج.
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

  /// هل يوجد مفتاح عام مضمّن صالح الشكل؟ (32 بايت Base64)
  static bool get hasPublicKey => _parsePublicKey(kOwnerRecoveryPublicKeyBase64) != null;

  static List<int>? _parsePublicKey(String base64Key) {
    final trimmed = base64Key.trim();
    if (trimmed.isEmpty) return null;
    try {
      final bytes = base64Decode(base64.normalize(trimmed));
      return bytes.length == 32 ? bytes : null;
    } catch (_) {
      return null;
    }
  }

  static String _b64url(List<int> bytes) => base64UrlEncode(bytes).replaceAll('=', '');

  /// يشفّر كلمة مرور بالمفتاح العام المضمّن (أو بمفتاح يُمرَّر
  /// للاختبارات). يرجع null إن لم يوجد مفتاح عام صالح — لا استثناء،
  /// حتى لا يتعطل إنشاء الحساب أبدًا بسبب غياب المفتاح.
  static Future<String?> encryptPassword(String password, {String? publicKeyBase64}) async {
    final recipientBytes = _parsePublicKey(publicKeyBase64 ?? kOwnerRecoveryPublicKeyBase64);
    if (recipientBytes == null) return null;

    final x25519 = X25519();
    final ephemeral = await x25519.newKeyPair();
    final ephemeralPublic = await ephemeral.extractPublicKey();
    final shared = await x25519.sharedSecretKey(
      keyPair: ephemeral,
      remotePublicKey: SimplePublicKey(recipientBytes, type: KeyPairType.x25519),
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

  /// يحفظ النسخة المشفرة الحالية لكلمة مرور المالك في جدول
  /// `owner_password_recovery` (صف واحد). بلا مفتاح عام: يحذف أي
  /// نسخة قديمة حتى لا تبقى نسخة لكلمة مرور لم تعد سارية، ويرجع
  /// false. لا يرمي استثناء أبدًا — فشل الحفظ يُسجَّل تشخيصيًا فقط،
  /// فلا يتعطل إنشاء الحساب أو تغيير كلمة المرور بسببه.
  /// `publicKeyBase64` للاختبارات فقط.
  static Future<bool> storeEncryptedOwnerPassword(String password, {String? publicKeyBase64}) async {
    try {
      final ciphertext = await encryptPassword(password, publicKeyBase64: publicKeyBase64);
      if (ciphertext == null) {
        await AppDb.db.delete('owner_password_recovery');
        return false;
      }
      final now = DateTime.now().toIso8601String();
      await AppDb.db.insert(
        'owner_password_recovery',
        {'id': 1, 'ciphertext': ciphertext, 'updated_at': now},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return true;
    } catch (e) {
      await Diag.warn('security', 'تعذّر حفظ النسخة المشفرة من كلمة مرور المالك: $e');
      return false;
    }
  }

  /// النص المشفر المحفوظ حاليًا ووقت آخر تحديث له، أو null إن لم
  /// توجد نسخة (لا مفتاح عام بعد، أو لم تُغيَّر كلمة المرور منذ
  /// تضمينه). يُعرض في الإعدادات لينسخه المالك لبرنامج فك التشفير.
  static Future<({String ciphertext, String updatedAt})?> storedCiphertext() async {
    try {
      final rows = await AppDb.db.query('owner_password_recovery', limit: 1);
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
