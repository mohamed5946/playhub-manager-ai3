import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/audit_repository.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/data/services/audit_service.dart';
import 'package:playhub_manager/src/data/services/diagnostics_service.dart';

import 'helpers/test_fixtures.dart';

void main() {
  late TestFixtures fixture;
  late AuditService audit;
  late AuditRepository repository;
  late int ownerId;
  late int cashierId;

  setUp(() async {
    fixture = await TestFixtures.create();
    final diagnostics = DiagnosticsService();
    diagnostics.attach(fixture.database);
    repository = AuditRepository(fixture.database);
    audit = AuditService(repository: repository, diagnostics: diagnostics);
    final users = UserRepository(fixture.database);
    ownerId = await users.createUser(
      username: 'owner',
      displayName: 'المالك',
      role: UserRole.owner,
      passwordHash: 'hash',
    );
    cashierId = await users.createUser(
      username: 'cashier',
      displayName: 'الكاشير',
      role: UserRole.cashier,
      passwordHash: 'hash',
    );
  });

  tearDown(() async {
    await fixture.close();
  });

  DateTime now() => DateTime.now();
  DateTime dayStart() => DateTime(now().year, now().month, now().day)
      .subtract(const Duration(days: 1));
  DateTime dayEnd() => DateTime(now().year, now().month, now().day)
      .add(const Duration(days: 1));

  test('التسجيل يحمل معرّف الفاعل وقبل/بعد', () async {
    await audit.record(
      action: 'تعديل منتج',
      actorUserId: ownerId,
      entityType: 'product',
      entityId: 7,
      details: 'شاي',
      beforeJson: const <String, Object?>{
        'sale_price_piasters': 500,
      },
      afterJson: const <String, Object?>{
        'sale_price_piasters': 600,
      },
    );

    final entries = await repository.queryByActorAndPeriod(
      actorUserIds: <int>[ownerId],
      from: dayStart(),
      to: dayEnd(),
    );
    expect(entries.length, 1);
    final entry = entries.first;
    expect(entry.actorUserId, ownerId);
    expect(entry.beforeJson, <String, Object?>{'sale_price_piasters': 500});
    expect(entry.afterJson, <String, Object?>{'sale_price_piasters': 600});
    expect(entry.entityType, 'product');
    expect(entry.entityId, 7);
  });

  test('الفلترة بالفاعل تعزل سجلات الموظفين عن بعضهم', () async {
    await audit.record(
      action: 'بدء جلسة',
      actorUserId: ownerId,
      entityType: 'session',
      entityId: 1,
    );
    await audit.record(
      action: 'بدء جلسة',
      actorUserId: cashierId,
      entityType: 'session',
      entityId: 2,
    );
    await audit.record(
      action: 'بدء جلسة',
      actorUserId: cashierId,
      entityType: 'session',
      entityId: 3,
    );

    final ownerEntries = await repository.queryByActorAndPeriod(
      actorUserIds: <int>[ownerId],
      from: dayStart(),
      to: dayEnd(),
    );
    expect(ownerEntries.length, 1);

    final cashierEntries = await repository.queryByActorAndPeriod(
      actorUserIds: <int>[cashierId],
      from: dayStart(),
      to: dayEnd(),
    );
    expect(cashierEntries.length, 2);

    expect(
      await repository.countByActorAndPeriod(
        actorUserIds: <int>[cashierId],
        from: dayStart(),
        to: dayEnd(),
      ),
      2,
    );
  });

  test('الصفوف القديمة بلا فاعل تظهر فقط عند طلب الكل', () async {
    // سجل قديم (legacy) بلا actor_user_id.
    await repository.log(action: 'حدث قديم', actor: '—');
    await audit.record(
      action: 'حدث جديد',
      actorUserId: ownerId,
    );

    final all = await repository.queryByActorAndPeriod(
      from: dayStart(),
      to: dayEnd(),
    );
    expect(all.length, 2);

    final onlyOwner = await repository.queryByActorAndPeriod(
      actorUserIds: <int>[ownerId],
      from: dayStart(),
      to: dayEnd(),
    );
    expect(onlyOwner.length, 1);
    expect(onlyOwner.first.action, 'حدث جديد');
  });

  test('النافذة الزمنية تستبعد ما قبلها وما بعدها', () async {
    await audit.record(action: 'حدث اليوم', actorUserId: ownerId);

    final past = await repository.queryByActorAndPeriod(
      actorUserIds: <int>[ownerId],
      from: dayStart().subtract(const Duration(days: 30)),
      to: dayStart(),
    );
    expect(past, isEmpty);

    final today = await repository.queryByActorAndPeriod(
      actorUserIds: <int>[ownerId],
      from: DateTime(now().year, now().month, now().day),
      to: DateTime(now().year, now().month, now().day)
          .add(const Duration(days: 1)),
    );
    expect(today.length, 1);
  });

  test('الصفحات من 100 سطر', () async {
    for (var i = 0; i < 105; i++) {
      await audit.record(action: 'حدث $i', actorUserId: ownerId);
    }
    final first = await repository.queryByActorAndPeriod(
      actorUserIds: <int>[ownerId],
      from: dayStart(),
      to: dayEnd(),
      limit: 100,
      offset: 0,
    );
    expect(first.length, 100);
    final rest = await repository.queryByActorAndPeriod(
      actorUserIds: <int>[ownerId],
      from: dayStart(),
      to: dayEnd(),
      limit: 100,
      offset: 100,
    );
    expect(rest.length, 5);
    expect(
      await repository.countByActorAndPeriod(
        actorUserIds: <int>[ownerId],
        from: dayStart(),
        to: dayEnd(),
      ),
      105,
    );
  });
}
