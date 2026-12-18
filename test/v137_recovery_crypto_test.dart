import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/password_service.dart';
import 'package:playhub_manager/services/recovery_crypto_service.dart';
import 'package:playhub_manager/services/recovery_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// v1.3.7 — بند 4 (كود إنشاء الحساب يُحسب ويعمل) وبند 10 (نسخة
/// مشفرة من كلمة مرور المالك بالمفتاح العام).
/// مفاتيح التيست مؤقتة تولَّد داخل التيست فقط ولا تُحفظ في أي ملف.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph137-rec');
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  /// فك تشفير يدوي بمكونات cryptography مباشرة — تحقق مستقل من
  /// صيغة PHR1 كما سيفكها برنامج فك التشفير المنفصل.
  Future<String> manualDecrypt(String ciphertext, SimpleKeyPair privateKey) async {
    final parts = ciphertext.split('.');
    expect(parts.length, 5);
    expect(parts[0], 'PHR1');
    expect(parts[1], 'x25519-hkdf-sha256-aes256gcm');
    List<int> dec(String s) => base64Url.decode(base64Url.normalize(s));
    final ephemeralPublic = dec(parts[2]);
    final nonce = dec(parts[3]);
    final sealed = dec(parts[4]);
    final ownPublic = await privateKey.extractPublicKey();
    final shared = await X25519().sharedSecretKey(
      keyPair: privateKey,
      remotePublicKey: SimplePublicKey(ephemeralPublic, type: KeyPairType.x25519),
    );
    final aesKey = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: shared,
      nonce: <int>[...ephemeralPublic, ...ownPublic.bytes],
      info: utf8.encode('playhub-recovery-v1'),
    );
    final clear = await AesGcm.with256bits().decrypt(
      SecretBox(
        sealed.sublist(0, sealed.length - 16),
        nonce: nonce,
        mac: Mac(sealed.sublist(sealed.length - 16)),
      ),
      secretKey: aesKey,
      aad: utf8.encode('PHR1.x25519-hkdf-sha256-aes256gcm'),
    );
    return utf8.decode(clear);
  }

  group('بند 4 — كود إنشاء الحساب', () {
    test('يُحسب في العداد ويعمل من «نسيت كلمة المرور؟» حتى تغييرها', () async {
      await AuthService.createUser('admin', 'oldpass1', 'admin', mustChange: false);
      await AuthService.setAdminPassword('oldpass1');
      // نفس ما تفعله شاشة الإعداد الأولي بالضبط.
      final setupCode = RecoveryService.generateVariableCode();
      await RecoveryService.storeVariableCodeHash(
        await PasswordService.hash(RecoveryService.normalizeCode(setupCode)),
      );

      final breakdown = await RecoveryService.recoveryCodeBreakdown();
      expect(breakdown.setupVariable, 1);
      expect(breakdown.total, 1);
      expect(await RecoveryService.activeRecoveryCodeCount(), 1);

      final kind = await RecoveryService.verifyRecoveryCode(setupCode);
      expect(kind, RecoveryCodeKind.variable);
      final fresh = await RecoveryService.completeRecovery(kind: kind!, newPassword: 'newpass99');
      expect(fresh, isNotNull);
      expect((await AuthService.login('admin', 'newpass99')).status, LoginStatus.ok);
      expect(await AuthService.verifyAdminPassword('newpass99'), isTrue);
      // الكود المستهلك مات، والجديد المعروض مرة واحدة صالح ومحسوب.
      expect(await RecoveryService.verifyRecoveryCode(setupCode), isNull);
      expect(await RecoveryService.activeRecoveryCodeCount(), 1);
      expect(await RecoveryService.verifyRecoveryCode(fresh!), RecoveryCodeKind.variable);
    });

    test('صفر أكواد عند غياب الكل، والرئيسي والقائمة يُحسبان معًا', () async {
      expect(await RecoveryService.activeRecoveryCodeCount(), 0);
      await RecoveryService.setMainCode('MainCode99');
      expect(await RecoveryService.activeRecoveryCodeCount(), 1);
      final secretDir = Directory('${dir.path}/install')..createSync();
      await RecoveryService.issueVariableCodeToFile(dirOverride: secretDir.path);
      final breakdown = await RecoveryService.recoveryCodeBreakdown();
      expect(breakdown.main, 1);
      expect(breakdown.list, 1);
      expect(breakdown.total, 2);
    });
  });

  group('بند 10 — النسخة المشفرة بالمفتاح العام', () {
    test('تشفير بمفتاح تيست مؤقت وفك يدوي بالمفتاح الخاص المقابل', () async {
      final keyPair = await X25519().newKeyPair();
      final publicKey = await keyPair.extractPublicKey();
      final ciphertext = await RecoveryCryptoService.encryptPassword(
        'owner-pass-123',
        publicKeyBase64: base64Encode(publicKey.bytes),
      );
      expect(ciphertext, isNotNull);
      expect(ciphertext!.startsWith('PHR1.x25519-hkdf-sha256-aes256gcm.'), isTrue);
      expect(ciphertext.contains('owner-pass-123'), isFalse);
      expect(await manualDecrypt(ciphertext, keyPair), 'owner-pass-123');

      // مفتاح خاص آخر لا يفكها، وأي عبث بالنص يفشل الفك.
      final other = await X25519().newKeyPair();
      await expectLater(manualDecrypt(ciphertext, other), throwsA(anything));
      final tampered = '${ciphertext.substring(0, ciphertext.length - 2)}AA';
      await expectLater(manualDecrypt(tampered, keyPair), throwsA(anything));
    });

    test('بلا مفتاح عام: لا نسخة محفوظة ولا كسر لإنشاء الحساب', () async {
      expect(RecoveryCryptoService.hasPublicKey, isFalse);
      expect(await RecoveryCryptoService.encryptPassword('whatever1'), isNull);
      expect(await RecoveryCryptoService.storeEncryptedOwnerPassword('whatever1'), isFalse);
      expect(await RecoveryCryptoService.storedCiphertext(), isNull);

      await AuthService.createUser('admin', 'ownerpass1', 'admin', mustChange: false);
      await AuthService.setAdminPassword('ownerpass1');
      expect((await AuthService.login('admin', 'ownerpass1')).status, LoginStatus.ok);
      expect(await RecoveryCryptoService.storedCiphertext(), isNull);
    });

    test('الحفظ في DB بمفتاح تيست، وغياب المفتاح لاحقًا يزيل النسخة القديمة', () async {
      final keyPair = await X25519().newKeyPair();
      final publicKey = await keyPair.extractPublicKey();
      final stored = await RecoveryCryptoService.storeEncryptedOwnerPassword(
        'owner-pass-456',
        publicKeyBase64: base64Encode(publicKey.bytes),
      );
      expect(stored, isTrue);
      final row = await RecoveryCryptoService.storedCiphertext();
      expect(row, isNotNull);
      expect(await manualDecrypt(row!.ciphertext, keyPair), 'owner-pass-456');

      // تغيير كلمة المرور بلا مفتاح عام لا يترك نسخة لكلمة لم تعد سارية.
      expect(
        await RecoveryCryptoService.storeEncryptedOwnerPassword('changed-pass', publicKeyBase64: ''),
        isFalse,
      );
      expect(await RecoveryCryptoService.storedCiphertext(), isNull);
    });

    test('migration من schema 7: جدول النسخة المشفرة يُضاف والبيانات تبقى', () async {
      await AppDb.close();
      final oldPath = '${dir.path}/old.db';
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final old = await databaseFactory.openDatabase(
        oldPath,
        options: OpenDatabaseOptions(
          version: 7,
          onCreate: (d, v) async {
            await d.execute('CREATE TABLE customers(id INTEGER PRIMARY KEY, name TEXT)');
            await d.insert('customers', {'name': 'عميل قديم'});
          },
        ),
      );
      await old.close();

      await AppDb.open(oldPath);
      expect(AppDb.schemaVersion, 9);
      final tables = await AppDb.db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='owner_password_recovery'",
      );
      expect(tables, isNotEmpty);
      final customers = await AppDb.db.query('customers');
      expect(customers.single['name'], 'عميل قديم');
      expect(customers.single['archived'], 0);
    });
  });
}
