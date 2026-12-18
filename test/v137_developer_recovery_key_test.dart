import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/theme.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:playhub_manager/features/developer/developer_gate.dart';
import 'package:playhub_manager/features/settings/settings_screen.dart';
import 'package:playhub_manager/providers.dart';
import 'package:playhub_manager/services/developer_invite_config.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/recovery_crypto_config.dart';
import 'package:playhub_manager/services/recovery_crypto_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// صفحة Developer المستقلة ورا كود دعوة: المفتاح العام ثابت
/// مضمّن في البرنامج، والتغطية لكل المستخدمين ونسخ نص الاستعادة.
void main() {
  late Directory dir;
  late String dbPath;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph137-dev');
    dbPath = '${dir.path}/t.db';
    await AppDb.open(dbPath);
    await Settings.load();
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  group('المفتاح العام الثابت', () {
    test('التشفير دائمًا بالمضمّن وأي قيمة إعدادات قديمة لا تغيّره', () async {
      expect(RecoveryCryptoService.hasPublicKey, isTrue);
      expect(RecoveryCryptoService.effectivePublicKeyBase64,
          kOwnerRecoveryPublicKeyBase64);
      await Settings.set(
          'owner_recovery_public_key', base64Encode(List.filled(32, 9)));
      expect(RecoveryCryptoService.effectivePublicKeyBase64,
          kOwnerRecoveryPublicKeyBase64);
      final ciphertext =
          await RecoveryCryptoService.encryptPassword('owner-pass-1');
      expect(ciphertext, isNotNull);
      expect(ciphertext!.split('.').length, 5);
      expect(
          RecoveryCryptoService.keyFingerprintOf(
              RecoveryCryptoService.effectivePublicKeyBase64),
          isNotNull);
    });

    test('تغطية دلوقتي بباسورد صح، وغلط ما يعملش نسخة', () async {
      final adminId = await AuthService.createUser(
          'admin', 'admin-pass-2', 'admin',
          mustChange: false);
      await AppDb.db.delete('owner_password_recovery');
      expect(
          await AuthService.coverUserNow(username: 'admin', password: 'wrong'),
          isNotNull);
      expect(await RecoveryCryptoService.ciphertextForUser(adminId), isNull);
      expect(
          await AuthService.coverUserNow(
              username: 'admin', password: 'admin-pass-2'),
          isNull);
      expect(await RecoveryCryptoService.ciphertextForUser(adminId), isNotNull);
      expect(
          (await RecoveryCryptoService.coverage()).single.coveredByCurrentKey,
          isTrue);
    });

    test('نسخة بمفتاح سابق تتجدد بالمفتاح الثابت أول دخول ناجح', () async {
      final adminId = await AuthService.createUser(
          'admin', 'admin-pass-4', 'admin',
          mustChange: false);
      final before = await RecoveryCryptoService.ciphertextForUser(adminId);
      await AppDb.db.update(
          'owner_password_recovery', {'key_fingerprint': 'previous-key'},
          where: 'user_id = ?', whereArgs: [adminId]);
      expect(
          (await RecoveryCryptoService.coverage()).single.coveredByCurrentKey,
          isFalse);
      final login = await AuthService.login('admin', 'admin-pass-4');
      expect(login.status, LoginStatus.ok);
      final after = await RecoveryCryptoService.ciphertextForUser(adminId);
      expect(after, isNotNull);
      expect(after, isNot(before));
      expect(
          (await RecoveryCryptoService.coverage()).single.coveredByCurrentKey,
          isTrue);
      await AuthService.login('admin', 'admin-pass-4');
      expect(await RecoveryCryptoService.ciphertextForUser(adminId), after);
    });

    test('كل المستخدمين ظاهرين ومتغطين: أدمن ومدير وكاشير', () async {
      await AuthService.createUser('admin', 'admin-pass-6', 'admin',
          mustChange: false);
      final managerId = await AuthService.createUser(
          'manager1', 'mgr-pass-1', 'manager',
          mustChange: false);
      final cashierId = await AuthService.createUser(
          'cashier1', 'cash-pass-1', 'cashier',
          mustChange: false);
      // إنشاء الحساب نفسه يعمل النسخة المشفرة لأي دور.
      expect(
          await RecoveryCryptoService.ciphertextForUser(managerId), isNotNull);
      expect(
          await RecoveryCryptoService.ciphertextForUser(cashierId), isNotNull);
      var coverage = await RecoveryCryptoService.coverage();
      expect(
          coverage.map((c) => c.username), ['admin', 'manager1', 'cashier1']);
      expect(coverage.map((c) => c.role), ['admin', 'manager', 'cashier']);
      expect(coverage.every((c) => c.coveredByCurrentKey), isTrue);

      // مستخدم قديم بلا نسخة: ظاهر «مش متغطي» ويتغطى أول دخول ناجح.
      await AppDb.db.delete('owner_password_recovery',
          where: 'user_id = ?', whereArgs: [cashierId]);
      coverage = await RecoveryCryptoService.coverage();
      final cashier = coverage.singleWhere((c) => c.username == 'cashier1');
      expect(cashier.hasCopy, isFalse);
      expect(cashier.coveredByCurrentKey, isFalse);
      await AuthService.login('cashier1', 'cash-pass-1');
      expect(
          await RecoveryCryptoService.ciphertextForUser(cashierId), isNotNull);
      expect(
          (await RecoveryCryptoService.coverage())
              .singleWhere((c) => c.username == 'cashier1')
              .coveredByCurrentKey,
          isTrue);

      // تغيير الباسورد يحدّث نسخة المدير، و«تغطية دلوقتي» تشتغل لغير الأدمن.
      await AppDb.db.delete('owner_password_recovery',
          where: 'user_id = ?', whereArgs: [managerId]);
      expect(
          await AuthService.coverUserNow(
              username: 'manager1', password: 'wrong'),
          isNotNull);
      expect(await RecoveryCryptoService.ciphertextForUser(managerId), isNull);
      expect(
          await AuthService.coverUserNow(
              username: 'manager1', password: 'mgr-pass-1'),
          isNull);
      expect(
          await RecoveryCryptoService.ciphertextForUser(managerId), isNotNull);
    });

    test('كود الدعوة: الصح بس يعدي', () {
      expect(verifyDeveloperInviteCode(kDeveloperInviteCode), isTrue);
      expect(verifyDeveloperInviteCode(' $kDeveloperInviteCode '), isTrue);
      expect(verifyDeveloperInviteCode(''), isFalse);
      expect(verifyDeveloperInviteCode('wrong-code'), isFalse);
    });

    test('migration من schema 9: النسخة القديمة تفضل كما هي', () async {
      await AppDb.close();
      final oldPath = '${dir.path}/old9.db';
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final old = await databaseFactory.openDatabase(
        oldPath,
        options: OpenDatabaseOptions(
          version: 9,
          onCreate: (d, v) async {
            await d.execute('''CREATE TABLE owner_password_recovery(
              id INTEGER PRIMARY KEY CHECK(id = 1),
              ciphertext TEXT NOT NULL,
              updated_at TEXT)''');
            await d.insert('owner_password_recovery', {
              'id': 1,
              'ciphertext': 'PHR1.old-copy',
              'updated_at': '2026-12-18T00:00:00'
            });
          },
        ),
      );
      await old.close();

      await AppDb.open(oldPath);
      expect(AppDb.schemaVersion, 11);
      expect(await RecoveryCryptoService.legacyCiphertext(), 'PHR1.old-copy');
      final cols =
          await AppDb.db.rawQuery('PRAGMA table_info(owner_password_recovery)');
      expect(cols.map((c) => c['name']),
          containsAll(['user_id', 'key_fingerprint', 'password_marker']));
    });
  });

  testWidgets('بوابة المطوّر: غلط ما يفتحش، صح يفتح وينسخ، والقفل يخفي',
      (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await AuthService.createUser('admin', 'admin-pass-7', 'admin',
          mustChange: false);
    });
    String? clipboard;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: DeveloperModeButton())),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    // من غير كود: لا بيانات مطوّر ظاهرة.
    expect(find.text('تفعيل وضع المطوّر'), findsOneWidget);
    expect(find.text('نسخ نص الاستعادة المشفر'), findsNothing);
    expect(find.text('Developer'), findsNothing);

    await t.tap(find.text('تفعيل وضع المطوّر'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('كود الدعوة'), findsOneWidget);

    // كود غلط: ما يفتحش حاجة ولا يكشف البيانات.
    await t.enterText(find.byType(TextField).last, 'wrong-code');
    await t.tap(find.text('تفعيل'));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('الكود غير صحيح'), findsOneWidget);
    expect(find.text('نسخ نص الاستعادة المشفر'), findsNothing);
    expect(clipboard, isNull);

    // كود صح: صفحة Developer المستقلة تفتح.
    await t.enterText(find.byType(TextField).last, kDeveloperInviteCode);
    await t.tap(find.text('تفعيل'));
    await t.pump();
    await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
    await t.pump(const Duration(milliseconds: 700));
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('Developer'), findsOneWidget);
    expect(find.text('مفعّلة'), findsOneWidget);
    expect(find.text('متغطي'), findsOneWidget);

    // نسخ نص الاستعادة المشفر من الصفحة (من غير باسورد أدمن —
    // الغرض لو الباسورد منسي؛ البوابة هي كود الدعوة).
    final copyBtn = find.text('نسخ نص الاستعادة المشفر').first;
    await t.ensureVisible(copyBtn);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(copyBtn);
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pump(const Duration(milliseconds: 400));
    expect(clipboard, isNotNull);
    expect(clipboard!.startsWith('PHR1.x25519-hkdf-sha256-aes256gcm.'), isTrue);
    expect(clipboard!.split('.').length, 5);

    // القفل يخفيها، وإعادة الفتح تطلب الكود من جديد.
    await t.ensureVisible(find.text('قفل وضع المطوّر'));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(seconds: 3));
    await t.tap(find.text('قفل وضع المطوّر'));
    await t.pump(const Duration(milliseconds: 700));
    await t.pump(const Duration(milliseconds: 700));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.pump(const Duration(milliseconds: 700));
    expect(find.text('Developer'), findsNothing);
    expect(find.text('نسخ نص الاستعادة المشفر'), findsNothing);
    await t.tap(find.text('تفعيل وضع المطوّر'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('كود الدعوة'), findsOneWidget);
    expect(find.text('نسخ نص الاستعادة المشفر'), findsNothing);
  });

  testWidgets('Developer مش ظاهر في الإعدادات المقفولة', (t) async {
    await t.pumpWidget(ProviderScope(
      overrides: [settingsUnlockedProvider.overrideWith((ref) => false)],
      child: MaterialApp(
        theme: buildTheme(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: SettingsScreen()),
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('الإعدادات مقفلة'), findsOneWidget);
    expect(find.text('Developer'), findsNothing);
    expect(find.text('المطوّر'), findsNothing);
  });

  testWidgets('Developer مش ظاهر في الإعدادات المفتوحة للأدمن', (t) async {
    t.view.physicalSize = const Size(1400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [settingsUnlockedProvider.overrideWith((ref) => true)],
      child: MaterialApp(
        theme: buildTheme(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: SettingsScreen()),
        ),
      ),
    ));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('المنتجات والأسعار'), findsOneWidget);
    expect(find.text('Developer', skipOffstage: false), findsNothing);
    expect(find.text('المطوّر', skipOffstage: false), findsNothing);
    expect(find.text('نسخ نص الاستعادة المشفر', skipOffstage: false),
        findsNothing);
  });
}
