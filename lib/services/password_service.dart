import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// تشفير كلمات المرور وأكواد الاستعادة ورقم الموظف (PIN) بخوارزمية
/// Argon2id — اتجاه واحد فقط، بلا SHA-256 (v1.3.3: استعادة كلمة المرور
/// والدخول برقم الموظف). النص المشفّر بصيغة PHC يحمل معاملاته معه.
class PasswordService {
  /// معاملات Argon2id: ذاكرة 19 ميجابايت، تكراران، تنفيذ تسلسلي.
  static const int memoryKb = 19456;
  static const int iterations = 2;
  static const int parallelism = 1;
  static const int hashLength = 32;
  static const int saltLength = 16;

  /// البادئة المخزّنة مع النص المشفّر لوصف المعاملات.
  static const String prefix = r'$argon2id$v=19$m=19456,t=2,p=1';

  static Argon2id _algorithm({int? hashLength}) => Argon2id(
        parallelism: parallelism,
        memory: memoryKb,
        iterations: iterations,
        hashLength: hashLength ?? PasswordService.hashLength,
      );

  /// يجهّز نصًا سريًا إلى نص قابل للتخزين في قاعدة البيانات.
  static Future<String> hash(String secret) async {
    final salt = _randomSalt(saltLength);
    final key = await _algorithm().deriveKeyFromPassword(
      password: secret,
      nonce: salt,
    );
    final digest = await key.extractBytes();
    return '$prefix\$${base64Encode(salt)}\$${base64Encode(digest)}';
  }

  /// يتحقق من نص سري مقابل النص المحفوظ — خطأ في الصيغة يعني مرفوضًا.
  static Future<bool> verify(String secret, String encoded) async {
    try {
      final parts = encoded.split(r'$');
      if (parts.length != 6) return false;
      if (parts[1] != 'argon2id' || parts[2] != 'v=19') return false;
      final salt = base64Decode(parts[4]);
      final expected = base64Decode(parts[5]);
      final key = await _algorithm(hashLength: expected.length).deriveKeyFromPassword(
        password: secret,
        nonce: salt,
      );
      final digest = await key.extractBytes();
      return _constantTimeEquals(digest, expected);
    } catch (_) {
      return false;
    }
  }

  /// مقارنة ثابتة الزمن تمنع استنتاج البايتات من فروق التوقيت.
  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var index = 0; index < a.length; index++) {
      diff |= a[index] ^ b[index];
    }
    return diff == 0;
  }

  static Uint8List _randomSalt(int length) {
    final random = Random.secure();
    final bytes = Uint8List(length);
    for (var index = 0; index < length; index++) {
      bytes[index] = random.nextInt(256);
    }
    return bytes;
  }
}
