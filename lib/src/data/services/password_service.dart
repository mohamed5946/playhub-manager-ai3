import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// تشفير كلمات المرور بخوارزمية Argon2id — اتجاه واحد فقط، بلا SHA-256.
class PasswordService {
  PasswordService();

  /// معاملات Argon2id: ذاكرة 19 ميجابايت، تكراران، تنفيذ تسلسلي.
  static const int memoryKb = 19456;
  static const int iterations = 2;
  static const int parallelism = 1;
  static const int hashLength = 32;
  static const int saltLength = 16;

  /// البادئة المخزّنة مع النص المشفّر لوصف المعاملات.
  static const String prefix = r'$argon2id$v=19$m=19456,t=2,p=1';

  /// الفاصل بين أجزاء النص المشفّر.
  static const String separator = r'$';

  /// يجهّز كلمة المرور إلى نص قابل للتخزين في قاعدة البيانات.
  Future<String> hash(String password) async {
    final salt = _randomSalt(saltLength);
    final algorithm = Argon2id(
      parallelism: parallelism,
      memory: memoryKb,
      iterations: iterations,
      hashLength: hashLength,
    );
    final key = await algorithm.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final digest = await key.extractBytes();
    return '$prefix$separator${base64Encode(salt)}$separator${base64Encode(digest)}';
  }

  /// يتحقق من كلمة المرور مقابل النص المحفوظ.
  Future<bool> verify(String password, String encoded) async {
    final parts = encoded.split(r'$');
    if (parts.length != 6) {
      return false;
    }
    if (parts[1] != 'argon2id' || parts[2] != 'v=19') {
      return false;
    }
    final salt = base64Decode(parts[4]);
    final expected = base64Decode(parts[5]);
    final algorithm = Argon2id(
      parallelism: parallelism,
      memory: memoryKb,
      iterations: iterations,
      hashLength: expected.length,
    );
    final key = await algorithm.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    final digest = await key.extractBytes();
    return _constantTimeEquals(digest, expected);
  }

  /// مقارنة ثابتة الزمن تمنع استنتاج البايتات من فروق التوقيت.
  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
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
