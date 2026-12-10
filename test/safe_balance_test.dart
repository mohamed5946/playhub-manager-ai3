import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/database.dart';
import 'package:playhub_manager/repos/shift_repo.dart';

/// v1.3.6 — الخزنة الثابتة (درج المكتب) عبر الورديات: الافتتاح المرحَّل،
/// والمصروف بلا وردية مفتوحة، وتحذير العجز حتى إقرار المالك.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ph136-safe');
    await AppDb.open('${dir.path}/t.db');
    await AppDb.db.insert('users', {
      'username': 'owner',
      'password_hash': 'x',
      'salt': 'y',
      'role': 'admin',
      'created_at': 0,
    });
  });

  tearDown(() async {
    await AppDb.close();
    await dir.delete(recursive: true);
  });

  test('بلا ورديات سابقة الرصيد صفر', () async {
    expect(await ShiftRepo.safeBalance(), 0);
  });

  test('الرصيد = فعليّ آخر وردية مغلقة', () async {
    final id = await ShiftRepo.open(1, 100);
    await ShiftRepo.close(id, 1000);
    expect(await ShiftRepo.safeBalance(), 1000);
  });

  test('افتتاح الوردية التالية = إجمالي السابقة بلا سحب أو مصروف', () async {
    final s1 = await ShiftRepo.open(1, 100);
    await ShiftRepo.close(s1, 100);
    expect(await ShiftRepo.safeBalance(), 100);
    final s2 = await ShiftRepo.open(1, 100);
    await ShiftRepo.close(s2, 200);
    final s3 = await ShiftRepo.open(1, 200);
    await ShiftRepo.close(s3, 1000);
    expect(await ShiftRepo.safeBalance(), 1000);
    expect(await ShiftRepo.pendingSafeAlerts(), isEmpty);
  });

  test('مصروف بلا وردية مفتوحة يُخصم من الخزنة لا من فراغ', () async {
    final id = await ShiftRepo.open(1, 0);
    await ShiftRepo.close(id, 1000);
    final r = await ShiftRepo.recordMovement(kind: 'expense', amount: 10, userId: 1, note: 'إصلاح دراع');
    expect(r.inShift, false);
    expect(r.shiftId, isNull);
    expect(await ShiftRepo.safeBalance(), 990);
  });

  test('مصروف بين ورديتين يقلّل افتتاح التالية', () async {
    final s1 = await ShiftRepo.open(1, 0);
    await ShiftRepo.close(s1, 1000);
    await ShiftRepo.recordMovement(kind: 'expense', amount: 10, userId: 1, note: 'إصلاح دراع');
    final s2 = await ShiftRepo.open(1, 990);
    expect(await ShiftRepo.pendingSafeAlerts(), isEmpty);
    await ShiftRepo.close(s2, 990);
    expect(await ShiftRepo.safeBalance(), 990);
  });

  test('مصروف مع وردية مفتوحة يسجَّل عليها لا على الخزنة', () async {
    final id = await ShiftRepo.open(1, 500);
    final r = await ShiftRepo.recordMovement(kind: 'expense', amount: 50, userId: 1, note: 'x');
    expect((r.inShift, r.shiftId), (true, id));
    final sm = await ShiftRepo.summary(id);
    expect(sm.expected, 450);
    // والدرج «في» الوردية المفتوحة: رصيد الخزنة = متوقَّعها.
    expect(await ShiftRepo.safeBalance(), 450);
  });

  test('عدّ أقل من المتوقع ينشئ تحذيرًا يبقى حتى إقرار المالك', () async {
    final s1 = await ShiftRepo.open(1, 0);
    await ShiftRepo.close(s1, 1000);
    final s2 = await ShiftRepo.open(1, 900); // عجز 100
    final pending = await ShiftRepo.pendingSafeAlerts();
    expect(pending.length, 1);
    expect(pending.first['shortfall'], 100);
    expect(pending.first['shift_id'], s2);
    await ShiftRepo.acknowledgeSafeAlert(pending.first['id'] as int, 1);
    expect(await ShiftRepo.pendingSafeAlerts(), isEmpty);
  });

  test('عدّ مساوٍ للمتوقع لا ينشئ تحذيرًا', () async {
    final s1 = await ShiftRepo.open(1, 0);
    await ShiftRepo.close(s1, 1000);
    await ShiftRepo.open(1, 1000);
    expect(await ShiftRepo.pendingSafeAlerts(), isEmpty);
  });
}
