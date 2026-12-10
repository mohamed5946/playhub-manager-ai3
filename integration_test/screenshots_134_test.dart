// لقطات v1.3.4 من التطبيق الحقيقي (Linux تحت Xvfb) — تُشغَّل يدويًا فقط:
//   xvfb-run -a -s "-screen 0 1280x720x24" flutter drive \
//     --driver test_driver/integration_test.dart \
//     --target integration_test/screenshots_134_test.dart -d linux
// تكتب PNGs في PH_SHOTS_DIR. اختبارات الـ widget العادية لا تُستخدم هنا لأن
// flutter_tester لا يرسم هذا المشهد (blur) في بيئة الاختبار.
// ملاحظة: اختبار التحديثات (07) يجلب الإصدارات من GitHub فعلًا، فيُشغَّل
// بعد نشر v1.3.4 كإصدار مستقر.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:playhub_manager/app.dart';
import 'package:playhub_manager/core/avatars.dart';
import 'package:playhub_manager/core/widgets.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/features/shell/app_shell.dart';
import 'package:playhub_manager/providers.dart';
import 'package:playhub_manager/repos/maintenance_repo.dart';
import 'package:playhub_manager/repos/session_repo.dart';
import 'package:playhub_manager/repos/shift_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/pricing.dart';

final _shotsDir = Platform.environment['PH_SHOTS_DIR'] ?? 'build/screenshots-134';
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
    dir = await Directory.systemTemp.createTemp('ph134-shot');
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  /// مضخة + انتظار حقيقي: عمليات قاعدة البيانات/الملفات تتم في زمن حقيقي،
  /// لا في زمن الاختبار الوهمي — بدونه تفشل الـ expects بتذبذب.
  Future<void> _settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 700));
    await Future.delayed(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<void> pumpShell(WidgetTester tester, {String username = 'admin', String role = 'admin', int? userId}) async {
    container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) => AuthUser(userId ?? adminId, username, role, false)),
        settingsUnlockedProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);
    // فكّ الواجهة في الـ tearDown أيضًا (يعمل حتى لو فشل جسم الاختبار
    // قبل وصوله إلى _unmountShell الصريح) — وإلا يبقى mounted=true بعد
    // dispose الـ container ويقع الـ callback المتأخر في نافذة سباق.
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

  /// فكّ الواجهة قبل انتهاء الاختبار: مؤقّتات AppShell المتأخرة (2ث/4ث)
  /// تفحص mounted قبل bump — وبدون الفكّ تبقى mounted=true بعد dispose
  /// الـ container في tearDown فيقع الـ callback في نافذة سباق.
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

  /// قائمة PHDropdown في نفس صف جدول عنوانه rowLabel (الأيقونة والنص إخوة
  /// في الصف، فلا يصح find.ancestor — نختار القائمة على نفس ارتفاع السطر).
  Future<void> tapRowDropdown(WidgetTester tester, String rowLabel) async {
    await tester.ensureVisible(find.text(rowLabel));
    await _settle(tester);
    final labelCenter = tester.getCenter(find.text(rowLabel));
    final candidates = find.byType(PHDropdown<int?>);
    expect(candidates, findsWidgets);
    Finder? match;
    for (final e in candidates.evaluate()) {
      final c = tester.getCenter(find.byWidget(e.widget));
      if ((c.dy - labelCenter.dy).abs() < 40) {
        match = find.byWidget(e.widget);
        break;
      }
    }
    expect(match, isNotNull, reason: 'no dropdown on the $rowLabel row');
    await tester.tap(match!);
    await _settle(tester);
  }

  /// أدمن + وحدتان + 6 دراعات (5 و 6 احتياطي) + عميل + وردية مفتوحة.
  /// النسخ الاحتياطي التلقائي معطّل هنا: مؤقّت الواجهة (4 ثوانٍ) ينشئ نسخة
  /// بعمل ملفات حقيقي، وذيله غير المتزامن كان يقع بعد إغلاق القاعدة في tearDown.
  Future<void> seedBase() async {
    await Settings.set('setup_done', '1');
    await Settings.set('base_hourly', '30');
    await Settings.set('auto_backup', '0');
    adminId = await AuthService.createUser('admin', '1234', 'admin', mustChange: false);
    await ShiftRepo.open(adminId, 0);
    final now = DateTime.now().millisecondsSinceEpoch;
    final p1 = await AppDb.db.insert(
        'partitions', {'name': 'Partition 1', 'device_type': 'PS4', 'created_at': now});
    final p2 = await AppDb.db.insert(
        'partitions', {'name': 'Partition 2', 'device_type': 'PS4', 'created_at': now});
    for (var i = 1; i <= 6; i++) {
      await AppDb.db.insert('controllers', {
        'code': '$i',
        'partition_id': i <= 2 ? p1 : (i <= 4 ? p2 : null),
        'status': 'ok',
      });
    }
    await AppDb.db.insert('customers', {'name': 'عميل اختبار', 'created_at': now});
  }

  /// جلسة Fixed منتهية على وحدة ما: إيراد + إشغال للجدول في التحليلات.
  Future<void> seedEndedFixed(int partitionId, int elapsedMin, {bool withItem = false}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final shift = await ShiftRepo.openShiftFor(adminId);
    final cust = (await AppDb.db.query('customers', limit: 1)).first;
    final sId = await AppDb.db.insert('sessions', {
      'partition_id': partitionId,
      'type': 'fixed',
      'customer_id': cust['id'],
      'user_id': adminId,
      'shift_id': shift!['id'],
      'players': 1,
      'start_ts': now - elapsedMin * 60 * 1000,
      'planned_minutes': 60,
      'hourly_snapshot': 30,
      'policy_snapshot': const PricingPolicy().encode(),
      'status': 'active',
    });
    if (withItem) {
      await AppDb.db.insert(
          'session_items', {'session_id': sId, 'name': 'مياه', 'price': 12, 'qty': 1, 'ts': now});
    }
    await SessionRepo.end(sId);
  }

  testWidgets('01 — الدخول: الشعار الجديد ولا زر بصمة (معطّلة افتراضيًا)', (tester) async {
    await seedBase();
    await pumpGate(tester);
    expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
    expect(find.text('دخول بالبصمة'), findsNothing);
    await _capture(tester, '01-login-new-logo.png');
  });

  testWidgets('02 — تطبيق عدد الدراعات 13 لا يجمّد البرنامج (انحدار v1.3.4/5)', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await openSettingsTab(tester, 'الأجهزة / الـ Partitions');
    expect(find.text('يد التحكم 6'), findsOneWidget);
    // تطبيق العدد 13 من الواجهة نفسها (حقل العدد + زر تطبيق).
    final countField = find.ancestor(
      of: find.text('العدد'),
      matching: find.byType(TextField),
    );
    await tester.enterText(countField, '13');
    await tester.tap(find.text('تطبيق'));
    // عدة إطارات متتالية: مع الحلقة القديمة كانت إعادة البناء لا تنتهي.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.text('يد التحكم 13'), findsOneWidget);
    expect(find.text('يد التحكم 11'), findsOneWidget);
    await _capture(tester, '02-controllers-13.png');
    // الواجهة ما زالت تستجيب: تنقّل لصفحة أخرى والعودة.
    await goPage(tester, 'stations');
    expect(find.text('Partition 1'), findsOneWidget);
    await goPage(tester, 'settings');
    // الخروج من الإعدادات يقفلها تلقائيًا (سلوك مقصود) — نعيد فتحها هنا.
    container.read(settingsUnlockedProvider.notifier).state = true;
    await _settle(tester);
    await tester.tap(find.text('الأجهزة / الـ Partitions').first);
    await _settle(tester);
    expect(find.text('يد التحكم 13'), findsOneWidget);
    await _unmountShell(tester);
  });

  testWidgets('03 — قائمة الوحدة لدراع 11 تفتح كاملة (لا قصّ)', (tester) async {
    await seedBase();
    await MaintenanceRepo.setControllerCount(13);
    await pumpShell(tester);
    await openSettingsTab(tester, 'الأجهزة / الـ Partitions');
    final menuBefore = find.text('احتياطي — بدون وحدة').evaluate().length;
    await tapRowDropdown(tester, 'يد التحكم 11');
    // فتح القائمة يضيف نسخة واحدة من الخيار داخل الـ Overlay.
    expect(find.text('احتياطي — بدون وحدة').evaluate().length, menuBefore + 1);
    expect(find.text('Partition 1'), findsWidgets);
    expect(find.text('Partition 2'), findsWidgets);
    await _capture(tester, '03-dropdown-11-full.png');
    await _unmountShell(tester);
  });

  testWidgets('04 — المحل: مفاتيح ON/OFF + سرعة الحركة', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await openSettingsTab(tester, 'المحل');
    expect(find.text('السماح للكاشير بتطبيق خصم (بسبب مسجّل)'), findsOneWidget);
    expect(find.text('فتح وردية تلقائيًا عند تشغيل البرنامج'), findsOneWidget);
    expect(find.byType(PHToggle), findsWidgets);
    expect(find.text('سرعة الحركة'), findsOneWidget);
    expect(find.text('بطيئة'), findsOneWidget);
    expect(find.text('متوسطة'), findsOneWidget);
    expect(find.text('سريعة'), findsOneWidget);
    await tester.ensureVisible(find.text('سريعة'));
    await _settle(tester);
    await tester.tap(find.text('سريعة'));
    await _settle(tester);
    expect(Settings.get('anim_speed'), 'fast');
    await _capture(tester, '04-shop-toggles-speed.png');
    await _unmountShell(tester);
  });

  testWidgets('05 — الأمان: البصمة غير متاحة على Linux (بلا كراش)', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await openSettingsTab(tester, 'الأمان والتدقيق');
    expect(find.text('دخول بالبصمة (الأدمن فقط)'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.textContaining('غير متاح على هذا الجهاز'), findsOneWidget);
    await _capture(tester, '05-security-fingerprint-unavailable.png');
    await _unmountShell(tester);
  });

  testWidgets('06 — التحليلات: % الإشغال منفصلة عن الإيراد', (tester) async {
    await seedBase();
    await seedEndedFixed(1, 75, withItem: true);
    await seedEndedFixed(2, 60);
    await pumpShell(tester);
    await goPage(tester, 'insights');
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.textContaining('ج.م'), findsWidgets);
    expect(find.textContaining('%'), findsWidgets);
    // انزل لجدول مقارنة الأجهزة نفسه (تحت المخطط) قبل اللقطة.
    await tester.scrollUntilVisible(find.text('مقارنة أداء الأجهزة'), 250);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await _capture(tester, '06-insights-separated.png');
    await _unmountShell(tester);
  });

  testWidgets('07 — التحديثات: v1.3.4 الأحدث ولا تجريبي', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await goPage(tester, 'updates');
    // جلب حي من GitHub — انتظار حقيقي حتى تصل الاستجابة (حتى 8 ثوانٍ).
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      await Future.delayed(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      if (find.textContaining('أنت على أحدث إصدار (v1.3.4)').evaluate().isNotEmpty) break;
    }
    expect(find.textContaining('أنت على أحدث إصدار (v1.3.4)'), findsOneWidget);
    expect(find.text('تجريبي'), findsNothing);
    expect(find.textContaining('v1.3.4'), findsWidgets);
    await _capture(tester, '07-updates-v134-latest.png');
    await _unmountShell(tester);
  });

  testWidgets('08 — الأفاتار: الأدمن يرى الـ 7 ويختار البوس', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await tester.tap(find.text('A'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('الملف الشخصي'), findsOneWidget);
    expect(find.text('الأفاتار'), findsOneWidget);
    // 7 شخصيات فقط — بلا معاينة ClipOval لأن الأفاتار غير مضبوط أصلًا.
    expect(find.byType(ClipOval), findsNWidgets(7));
    await _capture(tester, '08a-avatar-picker-admin.png');
    // اختيار البوس (آخر شخصية) ثم حفظ.
    await tester.tap(find.byType(ClipOval).last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('شخصيتك: ${kAvatarLabels[kAvatarBossKey]!}'), findsOneWidget);
    await tester.tap(find.text('حفظ'));
    await _settle(tester);
    expect(find.text('الملف الشخصي'), findsNothing);
    await _capture(tester, '08b-sidebar-avatar-boss.png');
    await _unmountShell(tester);
  });

  testWidgets('09 — الأفاتار: الموظف يرى 6 فقط (بلا بوس)', (tester) async {
    await seedBase();
    final cashierId = await AuthService.createUser('kashier1', 'pass1234', 'cashier', mustChange: false);
    await pumpShell(tester, username: 'kashier1', role: 'cashier', userId: cashierId);
    await tester.tap(find.text('K'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('الملف الشخصي'), findsOneWidget);
    expect(find.text('الأفاتار'), findsOneWidget);
    // 6 شخصيات فقط — بلا معاينة ClipOval لأن الأفاتار غير مضبوط أصلًا (لا بوس).
    expect(find.byType(ClipOval), findsNWidgets(6));
    await tester.tap(find.byType(ClipOval).last);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('شخصيتك: ${kAvatarLabels['char-6']!}'), findsOneWidget);
    await tester.tap(find.text('حفظ'));
    await _settle(tester);
    expect(find.text('الملف الشخصي'), findsNothing);
    await _capture(tester, '09-employee-avatar.png');
    await _unmountShell(tester);
  });

  testWidgets('10 — عن التطبيق: v1.3.4 بالشعار الجديد', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await goPage(tester, 'about');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('v1.3.4'), findsOneWidget);
    await _capture(tester, '10-about-v134.png');
    await _unmountShell(tester);
  });
}
