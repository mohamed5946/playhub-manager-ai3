// لقطات v1.3.5 من التطبيق الحقيقي (Linux تحت Xvfb) — تُشغَّل يدويًا فقط:
//   xvfb-run -a -s "-screen 0 1280x720x24" flutter drive \
//     --driver test_driver/integration_test.dart \
//     --target integration_test/screenshots_135_test.dart -d linux
// تكتب PNGs في PH_SHOTS_DIR.
// ملاحظات:
// - اختبار التحديثات (06) يجلب الإصدارات من GitHub فعلًا، فيُشغَّل
//   بعد نشر v1.3.5 كإصدار مستقر.
// - اختبار (07) يعرض زر «تنزيل التحديث» بإصدار تجريبي مُحقون (v1.3.6
//   وهمي) لأن الزر لا يظهر إلا عند وجود إصدار أحدث من المثبّت —
//   التنزيل والتحقق الحقيقيان في اختبار (08) ضد أصول v1.3.5 الحية.
// - البصمة نفسها لا يمكن إثباتها على Linux (بلا حسّاس): مسار الكود
//   والواجهة هنا، والتحقق الميداني على لابتوب محمد ما زال مطلوبًا.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:playhub_manager/app.dart';
import 'package:playhub_manager/core/theme.dart';
import 'package:playhub_manager/core/widgets.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/features/shell/app_shell.dart';
import 'package:playhub_manager/features/updates/updates_screen.dart';
import 'package:playhub_manager/providers.dart';
import 'package:playhub_manager/repos/shift_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/recovery_service.dart';
import 'package:playhub_manager/services/update_service.dart';

final _shotsDir = Platform.environment['PH_SHOTS_DIR'] ?? 'build/screenshots-135';
final _shotKey = GlobalKey();

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pump(const Duration(milliseconds: 300));
  final boundary = _shotKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 1.0);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  final bytes = byteData!.buffer.asUint8List();
  final dir = Directory(_shotsDir);
  await dir.create(recursive: true);
  await File('${dir.path}/$name').writeAsBytes(bytes);
  // ignore: avoid_print
  print('shot: ${dir.path}/$name (${bytes.length} bytes)');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late int adminId;
  late ProviderContainer container;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph135-shot');
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  Future<void> _settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 700));
    await Future.delayed(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<void> pumpShell(WidgetTester tester, {String username = 'admin', String role = 'admin', int? userId, bool locked = false}) async {
    container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) => AuthUser(userId ?? adminId, username, role, false)),
        settingsUnlockedProvider.overrideWith((ref) => !locked),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(() async {
      try {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      } catch (_) {}
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(key: _shotKey, child: const PlayHubApp()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 900));
  }

  Future<void> goPage(WidgetTester tester, String id) async {
    container.read(pageProvider.notifier).state = id;
    await _settle(tester);
  }

  Future<void> _unmountShell(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  Future<void> pumpGate(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(child: RepaintBoundary(key: _shotKey, child: const PlayHubApp())),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 900));
  }

  Future<void> openSettingsTab(WidgetTester tester, String tabLabel) async {
    await goPage(tester, 'settings');
    await tester.tap(find.text(tabLabel).first);
    await _settle(tester);
  }

  Future<void> seedBase() async {
    await Settings.set('setup_done', '1');
    await Settings.set('base_hourly', '30');
    await Settings.set('auto_backup', '0');
    adminId = await AuthService.createUser('admin', '1234', 'admin', mustChange: false);
    await ShiftRepo.open(adminId, 0);
    final now = DateTime.now().millisecondsSinceEpoch;
    final p1 = await AppDb.db.insert('partitions', {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': now});
    for (var i = 1; i <= 2; i++) {
      await AppDb.db.insert('controllers', {'code': '$i', 'partition_id': p1, 'status': 'ok'});
    }
  }

  testWidgets('01 — الدخول: رابط الاستعادة موجود، ولا بوابة اسم قبل البصمة', (tester) async {
    await seedBase();
    await pumpGate(tester);
    expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
    // على Linux بلا حسّاس لا يظهر زر البصمة أصلًا (متوقع)؛ إزالة بوابة
    // «اكتب اسم المستخدم أولًا» مثبتة بالكود واختبار الوحدة.
    expect(find.text('دخول بالبصمة'), findsNothing);
    await _capture(tester, '01-login-135.png');
  });

  testWidgets('02 — المحل: مفاتيح بلا نص تشغيل/إيقاف + تباعد صفوف الكاشير', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await openSettingsTab(tester, 'المحل');
    expect(find.text('السماح للكاشير بتطبيق خصم (بسبب مسجّل)'), findsOneWidget);
    expect(find.text('السماح للكاشير بتسجيل مصروف'), findsOneWidget);
    expect(find.byType(PHToggle), findsWidgets);
    // v1.3.5: لا نص «تشغيل» ولا «إيقاف» في أي مفتاح في التطبيق كله.
    expect(find.text('تشغيل'), findsNothing);
    expect(find.text('إيقاف'), findsNothing);
    await tester.ensureVisible(find.text('السماح للكاشير بتسجيل مصروف'));
    await _settle(tester);
    await _capture(tester, '02-shop-toggles-no-text.png');
    await _unmountShell(tester);
  });

  testWidgets('03 — الأمان: قسم كود الاستعادة + إنشاء كود يظهر في العدّاد', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await openSettingsTab(tester, 'الأمان والتدقيق');
    expect(find.text('كود الاستعادة'), findsOneWidget);
    expect(find.text('إنشاء كود متغيّر'), findsOneWidget);
    expect(find.textContaining('secret.txt'), findsWidgets);
    await tester.ensureVisible(find.text('إنشاء كود متغيّر'));
    await _settle(tester);
    await _capture(tester, '03a-security-recovery-section.png');
    await tester.tap(find.text('إنشاء كود متغيّر'));
    await _settle(tester);
    expect(find.textContaining('الأكواد الصالحة الآن: 1'), findsOneWidget);
    await _capture(tester, '03b-security-recovery-1-code.png');
    await _unmountShell(tester);
    // تنظيف: ملف secret.txt الذي أنشأه الاختبار في مجلد حزمة Linux.
    final path = await RecoveryService.secretFilePath();
    await File(path).delete().catchError((_) => File(path));
  });

  testWidgets('04 — استعادة كلمة المرور: كود من القائمة يُقبل مرة واحدة ثم يُستهلك', (tester) async {
    await seedBase();
    final issued = await RecoveryService.issueVariableCodeToFile();
    await pumpGate(tester);
    await tester.tap(find.text('نسيت كلمة المرور؟'));
    await _settle(tester);
    expect(find.text('استعادة كلمة مرور المالك'), findsOneWidget);
    final codeField = find.ancestor(of: find.text('كود الاستعادة'), matching: find.byType(TextField));
    await tester.enterText(codeField, issued.code);
    await tester.tap(find.text('تحقق من الكود'));
    await _settle(tester);
    expect(find.textContaining('تم التحقق بكود من قائمة الأكواد المتغيّرة'), findsOneWidget);
    await _capture(tester, '04a-recovery-dialog-verified.png');
    final passField = find.ancestor(of: find.text('كلمة المرور الجديدة'), matching: find.byType(TextField));
    final confirmField = find.ancestor(of: find.text('تأكيد كلمة المرور الجديدة'), matching: find.byType(TextField));
    await tester.enterText(passField, 'newpass99');
    await tester.enterText(confirmField, 'newpass99');
    await tester.tap(find.text('حفظ كلمة المرور'));
    await _settle(tester);
    expect(find.text('استعادة كلمة مرور المالك'), findsNothing);
    // الكود استُهلك: خرج من الملف ومن قاعدة البيانات.
    expect(await RecoveryService.readSecretCodes(), isEmpty);
    expect(await RecoveryService.verifyRecoveryCode(issued.code), isNull);
    // الدخول بالكلمة الجديدة يعمل.
    final userField = find.ancestor(of: find.text('اسم المستخدم'), matching: find.byType(TextField));
    final loginPassField = find.ancestor(of: find.text('كلمة المرور'), matching: find.byType(TextField));
    await tester.enterText(userField, 'admin');
    await tester.enterText(loginPassField, 'newpass99');
    await tester.tap(find.text('دخول'));
    await _settle(tester);
    expect(find.text('الإعدادات'), findsWidgets);
    await _capture(tester, '04b-login-with-new-password.png');
    await _unmountShell(tester);
    final path = await RecoveryService.secretFilePath();
    await File(path).delete().catchError((_) => File(path));
  });

  testWidgets('05 — بوابة الإعدادات: على Linux بلا بصمة تظهر نافذة كلمة المرور', (tester) async {
    await seedBase();
    await pumpShell(tester, locked: true);
    await tester.tap(find.text('الإعدادات').first);
    await _settle(tester);
    expect(find.text('إعدادات الأدمن'), findsOneWidget);
    await _capture(tester, '05-settings-gate-password-fallback.png');
    final passField = find.ancestor(of: find.text('كلمة المرور'), matching: find.byType(TextField));
    await tester.enterText(passField, '1234');
    await tester.tap(find.text('فتح'));
    await _settle(tester);
    expect(find.text('المنتجات والأسعار'), findsOneWidget);
    await _unmountShell(tester);
  });

  testWidgets('06 — التحديثات: v1.3.5 الأحدث (جلب حي من GitHub)', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await goPage(tester, 'updates');
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      await Future.delayed(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      if (find.textContaining('أنت على أحدث إصدار (v1.3.5)').evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('أنت على أحدث إصدار (v1.3.5)'), findsOneWidget);
    expect(find.text('تجريبي'), findsNothing);
    await _capture(tester, '06-updates-v135-latest.png');
    await _unmountShell(tester);
  });

  testWidgets('07 — التحديثات: زر «تنزيل التحديث» (إصدار أحدث مُحقون للعرض)', (tester) async {
    await seedBase();
    container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) => AuthUser(adminId, 'admin', 'admin', false)),
        settingsUnlockedProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(() async {
      try {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      } catch (_) {}
    });
    // إصدار وهمي أحدث — لعرض الزر فقط؛ التنزيل الحقيقي في اختبار 08.
    final fakeNewer = GhRelease.fromJson({
      'tag_name': 'v1.3.6',
      'name': 'PlayHub v1.3.6',
      'prerelease': false,
      'assets': [
        {'name': 'PlayHub-Manager-Setup-1.3.6.exe', 'browser_download_url': 'https://example.com/setup-1.3.6.exe'},
        {'name': 'PlayHub-Manager-Setup-1.3.6.exe.sha256', 'browser_download_url': 'https://example.com/setup-1.3.6.exe.sha256'},
      ],
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(
          key: _shotKey,
          child: MaterialApp(
            theme: buildTheme(),
            locale: const Locale('ar', 'EG'),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
            home: Scaffold(body: UpdatesScreen(initialReleases: [fakeNewer])),
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(find.textContaining('يوجد إصدار أحدث: v1.3.6'), findsOneWidget);
    expect(find.text('تنزيل التحديث'), findsOneWidget);
    expect(find.text('فتح صفحة الإصدار'), findsWidgets);
    await _capture(tester, '07-updates-download-button-DEMO.png');
  });

  testWidgets('08 — التحديثات: تنزيل حقيقي لمثبّت v1.3.5 + تحقق SHA-256', (tester) async {
    await seedBase();
    final releases = await UpdateService.fetchReleases();
    final rel = UpdateService.latestStable(releases);
    expect(rel, isNotNull);
    expect(rel!.tag, 'v1.3.5');
    expect(UpdateService.setupAsset(rel), isNotNull);
    expect(UpdateService.hashAsset(rel, UpdateService.setupAsset(rel)!), isNotNull);
    final tmp = await Directory.systemTemp.createTemp('ph135-shot-dl');
    try {
      final r = await UpdateService.downloadAndVerify(rel, dirOverride: tmp.path);
      expect(r.ok, isTrue, reason: 'download/verify failed: ${r.error}');
      expect(r.path, isNotNull);
      final f = File(r.path!);
      expect(await f.exists(), isTrue);
      expect(await f.length(), greaterThan(10 * 1024 * 1024));
    } finally {
      await tmp.delete(recursive: true);
    }
  });

  testWidgets('09 — عن التطبيق: v1.3.5 بالشعار الجديد', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await goPage(tester, 'about');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('v1.3.5'), findsOneWidget);
    await _capture(tester, '09-about-v135.png');
    await _unmountShell(tester);
  });
}
