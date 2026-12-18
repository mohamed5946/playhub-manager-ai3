import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/theme.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/features/dashboard/dashboard_screen.dart';
import 'package:playhub_manager/features/shell/app_shell.dart' show pageProvider;
import 'package:playhub_manager/features/stations/live.dart';
import 'package:playhub_manager/features/stations/session_dialogs.dart' show showStartSession;
import 'package:playhub_manager/providers.dart';
import 'package:playhub_manager/repos/session_repo.dart';
import 'package:playhub_manager/repos/shift_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';

/// v1.3.7 — بنود لوحة التحكم والجلسة:
/// 1) صفر دراعات معيّنة = تنبيه صريح بدل «كل شيء على ما يرام».
/// 2) شريط تقدم الجلسة: نسبة صحيحة وتتحرك، وجلسة كاملة بدراع مسجل
///    (بدء ← تقدم ← إنهاء ← فاتورة) ضد قاعدة بيانات حقيقية مؤقتة.
/// 14/15/17) أرقام كبيرة مختصرة بخانة عشرية (1.5 مليون كما هي)، شارة تغيّر بلون حسب المعنى
///    بلا NaN%، وحالة فاضية بإرشاد وزر.
void main() {
  group('بند 14 — اختصار الأرقام الكبيرة بخانة عشرية', () {
    test('ألف ومليون، والسالب، وحدود التقريب', () {
      expect(compactNumberAr(0), '0');
      expect(compactNumberAr(999), '999');
      expect(compactNumberAr(1000), '1 ألف');
      expect(compactNumberAr(25400), '25.4 ألف');
      expect(compactNumberAr(999000), '999 ألف');
      expect(compactNumberAr(999499), '999.5 ألف');
      // لا «1000 ألف» أبدًا: التقريب لخانة عشرية يرقّي للوحدة الأعلى.
      expect(compactNumberAr(999950), '1 مليون');
      expect(compactNumberAr(1000000), '1 مليون');
      // طلب محمد: 1.5 مليون كما هي، لا تُقرَّب إلى «2 مليون».
      expect(compactNumberAr(1500000), '1.5 مليون');
      expect(compactNumberAr(1490000), '1.5 مليون');
      expect(compactNumberAr(1050000), '1.1 مليون');
      expect(compactNumberAr(1040000), '1 مليون');
      expect(compactNumberAr(2000000), '2 مليون');
      expect(compactNumberAr(1500000000), '1.5 مليار');
      expect(compactNumberAr(-25400), '-25.4 ألف');
      expect(compactNumberAr(-1500000), '-1.5 مليون');
    });

    test('بالجنيه: الصغير بالصيغة الكاملة والكبير مختصر', () {
      expect(compactEgpAr(500), '500 ج.م');
      expect(compactEgpAr(25400), '25.4 ألف ج.م');
      expect(compactEgpAr(1500000), '1.5 مليون ج.م');
      expect(compactEgpAr(3200000), '3.2 مليون ج.م');
    });
  });

  group('بند 15 — شارة التغيّر بلون حسب المعنى', () {
    test('زيادة خضراء ونقصان أحمر وثبات باهت', () {
      final up = revenueChangeBadge(1500, 1000)!;
      expect(up.label, '+50% عن امبارح');
      expect(up.color, C.green);
      final down = revenueChangeBadge(800, 1000)!;
      expect(down.label, '-20% عن امبارح');
      expect(down.color, C.red);
      final flat = revenueChangeBadge(1000, 1000)!;
      expect(flat.label, 'زي امبارح');
      expect(flat.color, C.text2);
    });

    test('امبارح صفر = لا شارة، بدل نسبة لا نهائية أو NaN%', () {
      expect(revenueChangeBadge(500, 0), isNull);
      expect(revenueChangeBadge(0, 0), isNull);
      expect(revenueChangeBadge(double.nan, 100), isNull);
    });
  });

  group('بند 1 — منطق تنبيه الدراعات', () {
    test('صفر دراعات أو بلا تعيين سليم = تنبيه؛ التحميل لا ينبّه', () {
      expect(needsControllerSetup(null), isFalse, reason: 'لسه بيحمّل');
      expect(needsControllerSetup(const []), isTrue, reason: 'صفر دراعات مسجلة');
      expect(
        needsControllerSetup(const [
          {'id': 1, 'partition_id': null, 'status': 'ok'},
        ]),
        isTrue,
        reason: 'مسجلة بس مش معيّنة لأي غرفة',
      );
      expect(
        needsControllerSetup(const [
          {'id': 1, 'partition_id': 1, 'status': 'faulty'},
        ]),
        isTrue,
        reason: 'معيّنة بس عطلانة',
      );
      expect(
        needsControllerSetup(const [
          {'id': 1, 'partition_id': 1, 'status': 'ok'},
        ]),
        isFalse,
      );
    });
  });

  group('بند 2 — نسبة تقدم الجلسة (حساب خالص)', () {
    final start = DateTime(2026, 12, 18, 12).millisecondsSinceEpoch;
    Map<String, Object?> fixed({int planned = 60, String status = 'active', int? pausedAt, int pausedTotal = 0, int? end}) => {
          'type': 'fixed',
          'status': status,
          'start_ts': start,
          'planned_minutes': planned,
          'paused_at': pausedAt,
          'paused_total_ms': pausedTotal,
          'end_ts': end,
        };

    test('تتحرك مع الوقت وتقف عند 100%', () {
      expect(sessionProgressFraction(fixed(), start), 0);
      expect(sessionProgressFraction(fixed(), start + 30 * 60 * 1000), 0.5);
      expect(sessionProgressFraction(fixed(), start + 90 * 60 * 1000), 1.0);
    });

    test('الإيقاف المؤقت يجمّدها والتمديد ينزّلها', () {
      final pausedAt = start + 15 * 60 * 1000;
      expect(
        sessionProgressFraction(fixed(status: 'paused', pausedAt: pausedAt), start + 45 * 60 * 1000),
        0.25,
        reason: 'نصف ساعة إيقاف لا تُحسب',
      );
      expect(sessionProgressFraction(fixed(planned: 120), start + 30 * 60 * 1000), 0.25,
          reason: 'بعد تمديد لـ 120 دقيقة');
    });

    test('غير محددة المدة أو مدة صفر = صفر بلا قسمة على صفر', () {
      expect(sessionProgressFraction({'type': 'payg', 'start_ts': start}, start + 3600000), 0);
      expect(sessionProgressFraction(fixed(planned: 0), start + 3600000), 0);
    });
  });

  testWidgets('بند 2 — الشريط مرسوم بالنسبة الصحيحة (50%)', (tester) async {
    final now = DateTime(2026, 12, 18, 12, 30).millisecondsSinceEpoch;
    final session = <String, Object?>{
      'type': 'fixed',
      'status': 'active',
      'start_ts': now - 30 * 60 * 1000,
      'planned_minutes': 60,
      'paused_total_ms': 0,
    };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tickProvider.overrideWith((ref) => Stream.value(now))],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: Padding(padding: const EdgeInsets.all(20), child: SessionProgress(session: session))),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('50%'), findsOneWidget);
    final bar = tester.widget<AnimatedFractionallySizedBox>(find.byType(AnimatedFractionallySizedBox));
    expect(bar.widthFactor, 0.5);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('قاعدة بيانات حقيقية مؤقتة', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ph137');
      await AppDb.open('${dir.path}/t.db');
      await Settings.load();
    });

    tearDown(() async {
      await AppDb.close();
      await dir.delete(recursive: true);
    });

    testWidgets('بند 1+17 — لوحة التحكم بصفر دراعات: تنبيه وإرشاد وزر، بلا «كل شيء على ما يرام»',
        (tester) async {
      tester.view.physicalSize = const Size(1500, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) => const AuthUser(1, 'محمد', 'admin', false)),
          ],
          child: const MaterialApp(
            home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: DashboardScreen())),
          ),
        ),
      );
      // مستقبلات قاعدة البيانات الحقيقية تكمل خارج fake-async.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.textContaining('سجّل الدراعات عشان تقدر تبدأ جلسات'), findsOneWidget);
      expect(find.text('كل شيء على ما يرام'), findsNothing);
      expect(find.text('سجّل الدراعات'), findsOneWidget, reason: 'زر يوصل لإعداد الدراعات');
      // حالة فاضية بإرشاد وزر بدل أصفار صامتة.
      expect(find.text('لسه مفيش حركة النهاردة'), findsOneWidget);
      expect(find.text('ابدأ جلسة'), findsWidgets);
      expect(find.textContaining('NaN'), findsNothing);
      // الرقم الكامل في Tooltip البطاقات.
      expect(find.byType(Tooltip), findsWidgets);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('بند 1 — زر «سجّل الدراعات» في اللوحة يفتح الإعدادات على تبويب الأجهزة والدراعات',
        (tester) async {
      tester.view.physicalSize = const Size(1500, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) => const AuthUser(1, 'محمد', 'admin', false)),
            settingsUnlockedProvider.overrideWith((ref) => true),
          ],
          child: Consumer(builder: (context, ref, _) {
            container = ProviderScope.containerOf(context);
            return const MaterialApp(
              home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: DashboardScreen())),
            );
          }),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      await tester.ensureVisible(find.text('سجّل الدراعات'));
      await tester.tap(find.text('سجّل الدراعات'));
      await tester.pump();
      expect(container.read(settingsTabProvider), 'partitions');
      expect(container.read(pageProvider), 'settings');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets('بند 1 — زر نافذة بدء الجلسة بصفر دراعات يوصل لإعداد الدراعات', (tester) async {
      tester.view.physicalSize = const Size(1500, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = DateTime.now().millisecondsSinceEpoch;
      late int pId;
      await tester.runAsync(() async {
        pId = await AppDb.db
            .insert('partitions', {'name': 'Partition 1', 'device_type': 'PS5', 'created_at': now});
      });
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUserProvider.overrideWith((ref) => const AuthUser(1, 'محمد', 'admin', false)),
            settingsUnlockedProvider.overrideWith((ref) => true),
          ],
          child: MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Consumer(builder: (context, ref, _) {
                  container = ProviderScope.containerOf(context);
                  return Center(
                    child: ElevatedButton(
                      onPressed: () => showStartSession(
                          context, ref, {'id': pId, 'name': 'Partition 1', 'device_type': 'PS5'}),
                      child: const Text('افتح بدء جلسة'),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('افتح بدء جلسة'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      // تحميل الدراعات من قاعدة البيانات الحقيقية يكمل خارج fake-async.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
      await tester.pump();

      expect(find.textContaining('سجّل الدراعات عشان تقدر تبدأ جلسات'), findsOneWidget);
      await tester.ensureVisible(find.text('سجّل الدراعات من الإعدادات'));
      await tester.tap(find.text('سجّل الدراعات من الإعدادات'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(container.read(settingsTabProvider), 'partitions');
      expect(container.read(pageProvider), 'settings');
      expect(find.text('سجّل الدراعات من الإعدادات'), findsNothing, reason: 'النافذة اتقفلت');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    test('بند 2 — جلسة كاملة بدراع مسجل: بدء ← تقدم ← إنهاء ← فاتورة', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final adminId = await AuthService.createUser('admin', '1234', 'admin', mustChange: false);
      await ShiftRepo.open(adminId, 0);
      final pId = await AppDb.db.insert('partitions', {'name': 'Partition 1', 'device_type': 'PS5', 'created_at': now});
      final ctrlId = await AppDb.db.insert('controllers', {'code': '1', 'partition_id': pId, 'status': 'ok'});

      // بدء جلسة محددة المدة بالدراع المسجل المعيّن.
      final sId = await SessionRepo.start(
        partitionId: pId,
        type: SType.fixed,
        userId: adminId,
        players: 1,
        plannedMinutes: 60,
        controllerIds: [ctrlId],
      );
      var s = (await SessionRepo.byId(sId))!;
      expect(s['status'], 'active');
      expect(s['controller_ids'], '[$ctrlId]');
      final startTs = s['start_ts'] as int;

      // التقدم: صفر عند البدء، النصف بعد 30 دقيقة، كامل عند 60.
      expect(sessionProgressFraction(s, startTs), 0);
      expect(sessionProgressFraction(s, startTs + 30 * 60 * 1000), 0.5);
      expect(sessionProgressFraction(s, startTs + 60 * 60 * 1000), 1.0);

      // محاكاة مرور 30 دقيقة فعلية ثم الإنهاء والدفع.
      await AppDb.db.update('sessions', {'start_ts': now - 30 * 60 * 1000}, where: 'id = ?', whereArgs: [sId]);
      s = (await SessionRepo.byId(sId))!;
      expect(sessionProgressFraction(s, DateTime.now().millisecondsSinceEpoch), closeTo(0.5, 0.01));

      await SessionRepo.end(sId);
      s = (await SessionRepo.byId(sId))!;
      expect(s['status'], 'ended');
      expect(s['play_amount'], 30, reason: '60 دقيقة مخططة × 30 ج.م/ساعة');
      // الشريط يقف عند لحظة الإنهاء ولا يكمل بعده.
      final frozen = sessionProgressFraction(s, DateTime.now().millisecondsSinceEpoch + 3600000);
      expect(frozen, closeTo(0.5, 0.01));

      final invoiceId = await SessionRepo.checkout(sessionId: sId, userId: adminId, userRole: 'admin', method: 'cash');
      final inv = (await AppDb.db.query('invoices', where: 'id = ?', whereArgs: [invoiceId])).first;
      expect(inv['total'], 30);
      s = (await SessionRepo.byId(sId))!;
      expect(s['status'], 'paid');
    });
  });
}
