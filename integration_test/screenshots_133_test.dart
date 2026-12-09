// لقطات v1.3.3 من التطبيق الحقيقي (Linux تحت Xvfb) — تُشغَّل يدويًا فقط:
//   xvfb-run -a -s "-screen 0 1280x720x24" flutter drive \
//     --driver test_driver/integration_test.dart \
//     --target integration_test/screenshots_133_test.dart -d linux
// تكتب PNGs في PH_SHOTS_DIR. اختبارات الـ widget العادية لا تُستخدم هنا لأن
// flutter_tester لا يرسم هذا المشهد (blur) في بيئة الاختبار.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:playhub_manager/app.dart';
import 'package:playhub_manager/features/shell/app_shell.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/providers.dart';
import 'package:playhub_manager/repos/session_repo.dart';
import 'package:playhub_manager/repos/shift_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';
import 'package:playhub_manager/services/pricing.dart';

final _shotsDir = Platform.environment['PH_SHOTS_DIR'] ?? 'build/screenshots-133';
final _shotKey = GlobalKey();

/// لقطة عبر RepaintBoundary: تعمل في التطبيق الحقيقي (takeScreenshot عبر
/// قناة integration_test غير منفَّذة على Linux).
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
    dir = await Directory.systemTemp.createTemp('ph133-shot');
    await AppDb.open('${dir.path}/t.db');
    await Settings.load();
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  Future<void> pumpShell(WidgetTester tester) async {
    container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) => AuthUser(adminId, 'admin', 'admin', false)),
        settingsUnlockedProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(key: _shotKey, child: const PlayHubApp()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 900));
  }

  /// تنقّل مباشر عبر pageProvider (الشريط الجانبي ListView كسول ولا يبني
  /// العناصر السفلية قبل التمرير إليها، فالنقر عليها من الاختبار غير موثوق).
  Future<void> goPage(WidgetTester tester, String id) async {
    container.read(pageProvider.notifier).state = id;
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<void> pumpGate(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(child: RepaintBoundary(key: _shotKey, child: const PlayHubApp())),
    );
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 900));
  }

  /// قاعدة مشتركة: إعداد مكتمل + أدمن + وحدتان + 6 دراعات (5 و 6 احتياطي) + عميل.
  Future<void> seedBase() async {
    await Settings.set('setup_done', '1');
    await Settings.set('base_hourly', '30');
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

  /// جلسة Fixed منتهية بتجاوز 15 دقيقة (أساسي 30 + بلوك 8) + بند 12 ج.م = إجمالي 50.
  Future<int> seedEndedFixedOverrun() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final shift = await ShiftRepo.openShiftFor(adminId);
    final cust = (await AppDb.db.query('customers', limit: 1)).first;
    final sId = await AppDb.db.insert('sessions', {
      'partition_id': 1,
      'type': 'fixed',
      'customer_id': cust['id'],
      'user_id': adminId,
      'shift_id': shift!['id'],
      'players': 1,
      'start_ts': now - 75 * 60 * 1000,
      'planned_minutes': 60,
      'hourly_snapshot': 30,
      'policy_snapshot': const PricingPolicy().encode(),
      'status': 'active',
    });
    await AppDb.db.insert(
        'session_items', {'session_id': sId, 'name': 'مياه', 'price': 12, 'qty': 1, 'ts': now});
    await SessionRepo.end(sId);
    return sId;
  }

  Future<void> openSettingsTab(WidgetTester tester, String tabLabel) async {
    await goPage(tester, 'settings');
    await tester.tap(find.text(tabLabel).first);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
  }

  testWidgets('01 — الدخول: رابط الاستعادة وزر الـ PIN', (tester) async {
    await seedBase();
    await pumpGate(tester);
    expect(find.text('نسيت كلمة المرور؟'), findsOneWidget);
    expect(find.text('دخول برقم الموظف PIN'), findsOneWidget);
    await _capture(tester, '01-login.png');
  });

  testWidgets('02 — الدخول برقم الموظف (PIN)', (tester) async {
    await seedBase();
    await pumpGate(tester);
    await tester.tap(find.text('دخول برقم الموظف PIN'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('رقم الموظف (PIN)'), findsOneWidget);
    expect(find.text('الدخول بكلمة المرور'), findsOneWidget);
    await _capture(tester, '02-login-pin.png');
  });

  testWidgets('03 — الإعداد الأول: خطوة أكواد الاستعادة', (tester) async {
    await pumpGate(tester);
    expect(find.text('كلمة مرور المالك'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '1234');
    await tester.enterText(fields.at(1), '1234');
    await tester.tap(find.text('التالي'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('التالي'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.text('التالي'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('أكواد استعادة كلمة المرور'), findsOneWidget);
    expect(find.byKey(const Key('setup-variable-recovery-code')), findsOneWidget);
    await _capture(tester, '03-setup-codes.png');
  });

  testWidgets('04 — الإعدادات: الوحدة مضغوطة + قسم احتياطي', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await openSettingsTab(tester, 'الأجهزة / الـ Partitions');
    await tester.ensureVisible(find.text('احتياطي'));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('احتياطي'), findsOneWidget);
    expect(find.text('الأيدي المعيّنة للوحدات'), findsOneWidget);
    await _capture(tester, '04-settings-controllers.png');
  });

  testWidgets('05 — الدفع: سطر الوقت الإضافي + اختيار التحصيل', (tester) async {
    await seedBase();
    await seedEndedFixedOverrun();
    await pumpShell(tester);
    await goPage(tester, 'stations');
    await tester.ensureVisible(find.text('الدفع وإصدار الفاتورة').first);
    await tester.tap(find.text('الدفع وإصدار الفاتورة').first);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('تحصيل الوقت الإضافي'), findsOneWidget);
    expect(find.text('المبلغ المدفوع نقدًا (ج.م)'), findsOneWidget);
    await _capture(tester, '05-checkout-overtime.png');
  });

  testWidgets('06 — حوار الباقي: زر أخضر للمحفظة + زر زجاجي للنقدي', (tester) async {
    await seedBase();
    await seedEndedFixedOverrun();
    await pumpShell(tester);
    await goPage(tester, 'stations');
    await tester.ensureVisible(find.text('الدفع وإصدار الفاتورة').first);
    await tester.tap(find.text('الدفع وإصدار الفاتورة').first);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    final tenderedField = find.ancestor(
      of: find.text('المبلغ المدفوع نقدًا (ج.م)'),
      matching: find.byType(TextField),
    );
    await tester.enterText(tenderedField, '55');
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('الباقي للعميل: 5'), findsOneWidget);
    await tester.ensureVisible(tenderedField);
    await tester.pump(const Duration(milliseconds: 500));
    await _capture(tester, '06a-checkout-tendered.png');
    await tester.ensureVisible(find.text('تأكيد الدفع').first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('تأكيد الدفع'));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('باقي مستحق للعميل'), findsOneWidget);
    expect(find.text('إضافة الباقي إلى محفظة العميل'), findsOneWidget);
    expect(find.text('تسليم الباقي نقدًا للعميل'), findsOneWidget);
    await _capture(tester, '06-change-dialog.png');
  });

  testWidgets('07 — الموظفون: حوار تعيين رقم الموظف (PIN)', (tester) async {
    await seedBase();
    await AuthService.createUser('cashier1', 'pass1234', 'cashier');
    await pumpShell(tester);
    await openSettingsTab(tester, 'الموظفون');
    await tester.ensureVisible(find.text('تعيين PIN').first);
    await tester.tap(find.text('تعيين PIN').first);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('رقم الموظف (PIN) —'), findsOneWidget);
    await _capture(tester, '07-employees-pin.png');
  });

  testWidgets('08 — عن التطبيق: الإصدار 1.3.3', (tester) async {
    await seedBase();
    await pumpShell(tester);
    await goPage(tester, 'about');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.textContaining('v1.3.3'), findsOneWidget);
    await _capture(tester, '08-about-v133.png');
  });
}
