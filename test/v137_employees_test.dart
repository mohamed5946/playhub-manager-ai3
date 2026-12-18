import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/permissions.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/features/employees/employees_screen.dart';
import 'package:playhub_manager/providers.dart';
import 'package:playhub_manager/repos/employee_repo.dart';
import 'package:playhub_manager/services/auth_service.dart';

/// v1.3.7 — نظام الموظفين المعتمد 18 ديسمبر:
/// جدول وإجازات وحضور تلقائي وتأخير/انصراف مبكر/غياب بتنبيه
/// وخصم مقترح لا ينزل من غير اعتماد الأدمن، خصم يدوي يظهر
/// للموظف، مرتبات، صلاحيات صفحات، حذف حساب بأرشفة أو نهائي.
/// كل البيانات هنا بيانات تيست في قاعدة مؤقتة.
void main() {
  late Directory dir;
  late int adminId;
  late int empId;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('playhub_emp_test');
    await AppDb.open('${dir.path}/test.db');
    await Settings.load();
    adminId = await AuthService.createUser('admin', 'admin123', Role.admin,
        mustChange: false);
    empId = await AuthService.createUser('karim', 'karim123', Role.cashier,
        fullName: 'كريم محمد أحمد السيد',
        salary: 6000,
        hireDate: DateTime(2026, 12, 1).millisecondsSinceEpoch,
        graceMinutes: 10,
        deductionKind: 'per_minute',
        deductionValue: 0);
    // جدول: كل الأيام 16:00 حتى 24:00
    await EmployeeRepo.setSchedule(
        empId, {for (var d = 1; d <= 7; d++) d: (16 * 60, 24 * 60)});
  });

  tearDownAll(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  group('حساب الخصم المقترح', () {
    test('بالدقيقة من الراتب: 6000/30/480 × 30 دقيقة = 12.5', () {
      expect(
          EmployeeRepo.proposedAmount(
              salary: 6000,
              kind: 'per_minute',
              value: 0,
              minutes: 30,
              shiftMinutes: 480),
          12.5);
    });
    test('ثابت ونسبة يومية وقيمة دقيقة صريحة', () {
      expect(
          EmployeeRepo.proposedAmount(
              salary: 6000,
              kind: 'fixed',
              value: 100,
              minutes: 5,
              shiftMinutes: 480),
          100);
      expect(
          EmployeeRepo.proposedAmount(
              salary: 6000,
              kind: 'daily_percent',
              value: 50,
              minutes: 5,
              shiftMinutes: 480),
          100);
      expect(
          EmployeeRepo.proposedAmount(
              salary: 6000,
              kind: 'per_minute',
              value: 2,
              minutes: 15,
              shiftMinutes: 480),
          30);
    });
  });

  group('صلاحيات الصفحات', () {
    test('الأدمن كل شيء، والموظف المفعّل له فقط، والإعدادات ممنوعة', () {
      expect(canViewPage(Role.admin, null, 'settings', (_) => false), isTrue);
      expect(
          canViewPage(Role.cashier, ['dashboard'], 'dashboard', (_) => true),
          isTrue);
      expect(
          canViewPage(Role.cashier, ['dashboard'], 'reports', (_) => true),
          isFalse);
      expect(
          canViewPage(
              Role.cashier, ['settings', 'employees'], 'settings', (_) => true),
          isFalse);
      // بلا صلاحيات مضبوطة يكمل بصلاحيات الدور
      expect(canViewPage(Role.cashier, null, 'reports', (r) => false), isFalse);
      expect(canViewPage(Role.cashier, null, 'stations', (r) => true), isTrue);
    });
  });

  group('الحضور والتأخير والانصراف المبكر', () {
    test('حضور متأخر بعد السماح يقترح خصمًا وينبّه، ولا ينزل بلا اعتماد',
        () async {
      // 18 ديسمبر 2026 جمعة، المعاد 16:00 + سماح 10، حضر 16:40 = تأخير 30
      await EmployeeRepo.checkIn(empId, now: DateTime(2026, 12, 18, 16, 40));
      final att = await EmployeeRepo.attendanceLog();
      expect(att.first['late_minutes'], 30);
      expect(att.first['status'], 'late');
      final pending = await EmployeeRepo.pendingDeductions();
      expect(pending.length, 1);
      expect(pending.first['kind'], 'late');
      expect(pending.first['amount'], 12.5);
      expect(await EmployeeRepo.unseenNotificationsCount(), 1);
      // المرتبات لا تتأثر قبل الاعتماد
      var payroll = await EmployeeRepo.payroll(2026, 12);
      expect(payroll.first['deductions_total'], 0);
      // الاعتماد ينزّله ويظهر للموظف
      await EmployeeRepo.decideDeduction(
          pending.first['id'] as int,
          approve: true,
          decidedBy: adminId);
      payroll = await EmployeeRepo.payroll(2026, 12);
      expect(payroll.first['deductions_total'], 12.5);
      expect(payroll.first['net'], 5987.5);
      final unseen = await EmployeeRepo.unseenDeductions(empId);
      expect(unseen.length, 1);
      await EmployeeRepo.markDeductionsSeen([unseen.first['id'] as int]);
      expect(await EmployeeRepo.unseenDeductions(empId), isEmpty);
    });

    test('انصراف مبكر يقترح خصمًا، والرفض (مستأذن) لا ينزّله', () async {
      await EmployeeRepo.checkOut(empId, now: DateTime(2026, 12, 18, 23, 0));
      final att = await EmployeeRepo.attendanceLog();
      expect(att.first['early_minutes'], 60);
      final pending = await EmployeeRepo.pendingDeductions();
      expect(pending.length, 1);
      expect(pending.first['kind'], 'early');
      await EmployeeRepo.decideDeduction(pending.first['id'] as int,
          approve: false, decidedBy: adminId);
      final payroll = await EmployeeRepo.payroll(2026, 12);
      expect(payroll.first['deductions_total'], 12.5); // لم يزد
      expect(await EmployeeRepo.unseenDeductions(empId), isEmpty);
    });

    test('يوم إجازة لا تأخير ولا غياب', () async {
      await EmployeeRepo.addLeave(empId, '2026-12-19', createdBy: adminId);
      await EmployeeRepo.checkIn(empId, now: DateTime(2026, 12, 19, 18, 0));
      final att = await EmployeeRepo.attendanceLog();
      final row = att.firstWhere((r) => r['day'] == '2026-12-19');
      expect(row['late_minutes'], 0);
      expect(await EmployeeRepo.pendingDeductions(), isEmpty);
    });

    test('غياب يوم عمل بلا إجازة ينبّه ويقترح خصم يومية', () async {
      // 20 ديسمبر بلا حضور وبلا إجازة، الفحص يوم 21
      final created =
          await EmployeeRepo.scanAbsences(now: DateTime(2026, 12, 21, 12));
      expect(created, greaterThanOrEqualTo(1));
      final pending = await EmployeeRepo.pendingDeductions();
      final absence =
          pending.where((d) => d['kind'] == 'absence').toList();
      expect(absence, isNotEmpty);
      expect(absence.first['amount'], 200); // يومية 6000/30
      // فحص تانٍ لا يكرر
      final again =
          await EmployeeRepo.scanAbsences(now: DateTime(2026, 12, 21, 13));
      expect(again, 0);
    });

    test('خصم يدوي معتمد فورًا ويظهر للموظف', () async {
      await EmployeeRepo.manualDeduction(
          userId: empId,
          amount: 150,
          reason: 'كسر دراع تحكم',
          createdBy: adminId,
          day: DateTime(2026, 12, 18));
      final unseen = await EmployeeRepo.unseenDeductions(empId);
      expect(unseen.length, 1);
      expect(unseen.first['amount'], 150);
    });

    test('التنبيهات تختفي من العداد بعد المشاهدة وتفضل في السجل', () async {
      expect(await EmployeeRepo.unseenNotificationsCount(),
          greaterThan(0));
      await EmployeeRepo.markNotificationsSeen();
      expect(await EmployeeRepo.unseenNotificationsCount(), 0);
      expect(await EmployeeRepo.notifications(), isNotEmpty);
    });
  });

  group('حذف حساب موظف', () {
    test('له تاريخ = أرشفة والسجلات سليمة، ومالوش = حذف نهائي', () async {
      final result = await EmployeeRepo.deleteEmployee(empId,
          currentUserId: adminId);
      expect(result, 'archived');
      final u = await EmployeeRepo.byId(empId);
      expect(u!['archived'], 1);
      expect(u['active'], 0);
      expect(await EmployeeRepo.attendanceLog(), isNotEmpty);
      expect(
          (await EmployeeRepo.employees())
              .any((e) => e['id'] == empId),
          isFalse);

      final freshId = await AuthService.createUser(
          'fresh', 'fresh123', Role.cashier);
      await EmployeeRepo.defaultSchedule(freshId);
      final r2 = await EmployeeRepo.deleteEmployee(freshId,
          currentUserId: adminId);
      expect(r2, 'deleted');
      expect(await EmployeeRepo.byId(freshId), isNull);
    });

    test('حساب الأدمن وحسابك لا يُحذفان', () async {
      expect(
          () => EmployeeRepo.deleteEmployee(adminId,
              currentUserId: adminId),
          throwsException);
    });
  });

  testWidgets('شاشة الموظفين تتبني بتبويباتها من غير overflow',
      (tester) async {
    tester.view.physicalSize = const Size(1500, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWith(
              (ref) => AuthUser(adminId, 'admin', Role.admin, false)),
        ],
        child: const MaterialApp(
          home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: EmployeesScreen())),
        ),
      ),
    );
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('الموظفون والحضور'), findsWidgets);
    expect(find.text('جدول الإجازات'), findsOneWidget);
    expect(find.text('المرتبات'), findsOneWidget);
    expect(find.text('التنبيهات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
