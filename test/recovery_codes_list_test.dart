import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/recovery_service.dart';

/// v1.3.5 — قائمة أكواد الاستعادة المتغيّرة (secret.txt + جدول
/// recovery_codes): إصدار كود → حفظه في الملف وبصمته في قاعدة
/// البيانات → التحقق منه → استهلاكه (يُزال من الملف ومن قاعدة البيانات).
void main() {
  late Directory dir;
  late Directory secretDir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph135-rec-list');
    secretDir = Directory('${dir.path}/install')..createSync();
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
    await AuthService.createUser('Mohamed', 'pass1234', 'admin', mustChange: false);
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  test('issue → الملف والبصمة → تحقق (variableList) → استهلاك يزيلهما', () async {
    final issued = await RecoveryService.issueVariableCodeToFile(dirOverride: secretDir.path);
    expect(await RecoveryService.readSecretCodes(dirOverride: secretDir.path), [issued.code]);
    expect(await RecoveryService.activeRecoveryCodeCount(), 1);
    expect(await RecoveryService.verifyRecoveryCode(issued.code), RecoveryCodeKind.variableList);

    final newCode = await RecoveryService.completeRecovery(
      kind: RecoveryCodeKind.variableList,
      newPassword: 'newpass99',
      usedCode: issued.code,
      dirOverride: secretDir.path,
    );
    expect(newCode, isNull);
    expect(await RecoveryService.readSecretCodes(dirOverride: secretDir.path), isEmpty);
    expect(await RecoveryService.activeRecoveryCodeCount(), 0);
    expect(await RecoveryService.verifyRecoveryCode(issued.code), isNull);

    // كلمة المرور تغيّرت فعلًا.
    final r = await AuthService.login('Mohamed', 'newpass99');
    expect(r.status, LoginStatus.ok);
  });

  test('الكود الـ 16 يُسقط الأقدم من الملف ومن قاعدة البيانات (الحد 15)', () async {
    String? first;
    for (var i = 0; i < 16; i++) {
      final issued = await RecoveryService.issueVariableCodeToFile(dirOverride: secretDir.path);
      first ??= issued.code;
    }
    final lines = await RecoveryService.readSecretCodes(dirOverride: secretDir.path);
    expect(lines.length, 15);
    expect(lines.contains(first), isFalse);
    expect(await RecoveryService.activeRecoveryCodeCount(), 15);
    expect(await RecoveryService.verifyRecoveryCode(first!), isNull);
    expect(await RecoveryService.verifyRecoveryCode(lines.last), RecoveryCodeKind.variableList);
  });

  test('secretFilePath مع override يشير إلى secret.txt في المجلد نفسه', () async {
    expect(
      await RecoveryService.secretFilePath(dirOverride: secretDir.path),
      p.join(secretDir.path, 'secret.txt'),
    );
  });
}
