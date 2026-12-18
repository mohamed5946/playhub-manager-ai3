import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/repos/maintenance_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/password_service.dart';
import 'package:playhub_manager/services/recovery_service.dart';

/// v1.3.3 — استعادة كلمة المرور (Argon2id) + الدخول برقم الموظف (PIN)
/// + الدراعات الاحتياطية لا تُسلَّم تلقائيًا أبدًا.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph133-rec');
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  group('PasswordService — Argon2id', () {
    test('hash/verify round-trip, wrong secret fails, garbage fails', () async {
      final hash = await PasswordService.hash('secret123');
      expect(hash.startsWith(r'$argon2id$v=19$m=19456,t=2,p=1$'), isTrue);
      expect(await PasswordService.verify('secret123', hash), isTrue);
      expect(await PasswordService.verify('wrong', hash), isFalse);
      expect(await PasswordService.verify('secret123', 'not-a-hash'), isFalse);
      expect(await PasswordService.verify('secret123', ''), isFalse);
    });

    test('same secret hashes differently (random salt)', () async {
      final a = await PasswordService.hash('same');
      final b = await PasswordService.hash('same');
      expect(a, isNot(b));
      expect(await PasswordService.verify('same', a), isTrue);
      expect(await PasswordService.verify('same', b), isTrue);
    });
  });

  group('RecoveryService — أكواد الاستعادة', () {
    test('generateVariableCode: 4 groups of 4, unambiguous alphabet', () {
      final code = RecoveryService.generateVariableCode();
      expect(code.split('-').length, 4);
      expect(RecoveryService.normalizeCode(code).length, 16);
      expect(code.contains('0') || code.contains('O') || code.contains('1') || code.contains('I'),
          isFalse);
    });

    test('variable code verifies once, then dies and a new one is issued', () async {
      final code = await RecoveryService.issueVariableCode();
      expect(await RecoveryService.verifyRecoveryCode(code), RecoveryCodeKind.variable);
      final fresh = await RecoveryService.consumeVariableCode();
      expect(await RecoveryService.verifyRecoveryCode(code), isNull);
      expect(await RecoveryService.verifyRecoveryCode(fresh), RecoveryCodeKind.variable);
    });

    test('main code stays valid across uses', () async {
      await RecoveryService.setMainCode('MainCode99');
      expect(await RecoveryService.verifyRecoveryCode('maincode99'), RecoveryCodeKind.main);
      expect(await RecoveryService.verifyRecoveryCode('MAINCODE99'), RecoveryCodeKind.main);
      expect(await RecoveryService.verifyRecoveryCode('MainCode99'), RecoveryCodeKind.main);
    });

    test('wrong codes fail; 5 failures lock recovery for 15 minutes', () async {
      await RecoveryService.issueVariableCode();
      for (var i = 0; i < 5; i++) {
        expect(await RecoveryService.verifyRecoveryCode('WRONG-CODE-$i'), isNull);
      }
      expect(await RecoveryService.isRecoveryLocked(), isTrue);
    });

    test('completeRecovery resets the owner password (login + settings key)', () async {
      await AuthService.createUser('admin', 'oldpass', 'admin', mustChange: false);
      await AuthService.setAdminPassword('oldpass');
      final code = await RecoveryService.issueVariableCode();
      final kind = await RecoveryService.verifyRecoveryCode(code);
      expect(kind, RecoveryCodeKind.variable);
      final fresh = await RecoveryService.completeRecovery(kind: kind!, newPassword: 'newpass99');
      expect(fresh, isNotNull);
      expect(fresh!.split('-').length, 4);
      final login = await AuthService.login('admin', 'newpass99');
      expect(login.status, LoginStatus.ok);
      expect((await AuthService.login('admin', 'oldpass')).status, LoginStatus.badCredentials);
      expect(await AuthService.verifyAdminPassword('newpass99'), isTrue);
      // الكود الجديد المعروض مرة واحدة يعمل، والقديم مات.
      expect(await RecoveryService.verifyRecoveryCode(fresh), RecoveryCodeKind.variable);
      expect(await RecoveryService.verifyRecoveryCode(code), isNull);
    });
  });

  group('PIN login — رقم الموظف', () {
    test('setPin + loginWithPin ok; wrong pin fails; clearPin removes it', () async {
      final id = await AuthService.createUser('cashier1', 'pass1234', 'cashier');
      expect(await AuthService.loginWithPin('cashier1', '1234'), isA<LoginResult>().having(
          (r) => r.status, 'status', LoginStatus.noPin));
      await AuthService.setPin(id, '1234');
      expect(await AuthService.hasPin(id), isTrue);
      final ok = await AuthService.loginWithPin('cashier1', '1234');
      expect(ok.status, LoginStatus.ok);
      expect(ok.user!.username, 'cashier1');
      expect((await AuthService.loginWithPin('cashier1', '9999')).status,
          LoginStatus.badCredentials);
      await AuthService.clearPin(id);
      expect(await AuthService.hasPin(id), isFalse);
      expect((await AuthService.loginWithPin('cashier1', '1234')).status, LoginStatus.noPin);
    });

    test('validatePin rejects short, long and non-digit PINs', () {
      expect(AuthService.validatePin('123'), isNotNull);
      expect(AuthService.validatePin('1234567'), isNotNull);
      expect(AuthService.validatePin('12a4'), isNotNull);
      expect(AuthService.validatePin('1234'), isNull);
      expect(AuthService.validatePin('123456'), isNull);
    });

    test('setPin throws on invalid PIN', () async {
      final id = await AuthService.createUser('cashier2', 'pass1234', 'cashier');
      await expectLater(AuthService.setPin(id, '12'), throwsException);
      await expectLater(AuthService.setPin(id, '1234567'), throwsException);
    });
  });

  group('الدراعات الاحتياطية — لا تُسلَّم تلقائيًا أبدًا', () {
    test('controllersForPartition + sessionControllers exclude spares', () async {
      await AppDb.db.insert('partitions', {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': 0});
      for (var i = 1; i <= 2; i++) {
        await AppDb.db
            .insert('controllers', {'code': '$i', 'partition_id': 1, 'status': 'ok'});
      }
      await AppDb.db.insert('controllers', {'code': '3', 'partition_id': null, 'status': 'ok'});

      final p1 = await MaintenanceRepo.controllersForPartition(1);
      expect([for (final c in p1) c['code']], ['1', '2']);

      final all = await MaintenanceRepo.controllers();
      expect(all.length, 3);
      // جلسة بلا أيدي مسجلة: الاحتياطي لا يظهر ضمن افتراضيات الوحدة.
      final fallback = MaintenanceRepo.sessionControllers({'controller_ids': null}, 1, all);
      expect([for (final c in fallback) c['code']], ['1', '2']);
      // لكن الاحتياطي متاح كبديل يدوي عند الاستبدال.
      final replacements =
          await MaintenanceRepo.availableReplacements(excludePartitionId: 1);
      expect([for (final c in replacements) c['code']], contains('3'));
    });
  });
}
