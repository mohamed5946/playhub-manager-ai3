import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/user.dart';
import 'package:playhub_manager/src/data/models/user_role.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/features/auth/auth_controller.dart';
import 'package:playhub_manager/src/features/auth/auth_state.dart';
import 'package:playhub_manager/src/features/records/records_screen.dart';
import 'package:playhub_manager/src/providers.dart';

class _SignedInAuthController extends AuthController {
  _SignedInAuthController(this.signedInUser);

  final User signedInUser;

  @override
  Future<AuthState> build() async => AuthState(user: signedInUser);
}

Future<void> _seedAudit(
  AppDatabase database, {
  required int actorId,
  required String actor,
  required String action,
  required DateTime at,
  Map<String, Object?>? beforeJson,
  Map<String, Object?>? afterJson,
}) async {
  await database.database.insert('audit_log', <String, Object?>{
    'action': action,
    'actor': actor,
    'actor_user_id': actorId,
    'entity_type': 'partition',
    'details': action,
    'before_json': beforeJson == null ? null : jsonEncode(beforeJson),
    'after_json': afterJson == null ? null : jsonEncode(afterJson),
    'created_at': at.toIso8601String(),
  });
}

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('صفوف النشاط تعرض تسميات عربية لا أسماء مفاتيح خام',
      (tester) async {
    final database = await AppDatabase.openInMemory();
    final users = UserRepository(database);
    final ownerId = await users.createUser(
      username: 'admin',
      displayName: 'المالك',
      role: UserRole.owner,
      passwordHash: 'hash',
      mustChangePassword: false,
    );
    final owner = (await users.findById(ownerId))!;

    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final midToday = startOfToday.add(
      Duration(minutes: now.difference(startOfToday).inMinutes ~/ 2),
    );

    await _seedAudit(
      database,
      actorId: ownerId,
      actor: 'admin',
      action: 'تعديل Partition',
      at: midToday,
      beforeJson: <String, Object?>{
        'name': 'Partition 1',
        'device_type': 'PS4',
        'room_class': 'standard',
        'hourly_rate_piasters': 6000,
        'status': 'available',
      },
      afterJson: <String, Object?>{
        'name': 'Partition 1',
        'device_type': 'PS5',
        'room_class': 'vip',
        'hourly_rate_piasters': 8000,
        'status': 'available',
      },
    );
    await _seedAudit(
      database,
      actorId: ownerId,
      actor: 'admin',
      action: 'إصدار فاتورة',
      at: midToday.subtract(const Duration(minutes: 1)),
      beforeJson: <String, Object?>{
        'status': 'running',
        'play_amount_piasters': 5000,
        'extras_amount_piasters': 1000,
      },
      afterJson: <String, Object?>{
        'status': 'ended',
        'total_amount_piasters': 6000,
      },
    );
    await _seedAudit(
      database,
      actorId: ownerId,
      actor: 'admin',
      action: 'تعديل منتج',
      at: midToday.subtract(const Duration(minutes: 2)),
      beforeJson: <String, Object?>{
        'name': 'شاي',
        'category': 'hotDrinks',
        'sale_price_piasters': 500,
        'purchase_price_piasters': 300,
      },
      afterJson: <String, Object?>{
        'name': 'شاي',
        'category': 'hotDrinks',
        'sale_price_piasters': 600,
        'purchase_price_piasters': 350,
      },
    );

    final container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(database),
        authControllerProvider
            .overrideWith(() => _SignedInAuthController(owner)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: RecordsScreen()),
          ),
        ),
      ),
    );
    await container.read(authControllerProvider.future);
    await tester.pumpAndSettle();

    expect(find.text('3 إجراء في الفترة'), findsOneWidget);

    // تسميات عربية بالمبالغ المنسقة.
    expect(find.textContaining('نوع الجهاز: PS4 ← PS5'), findsOneWidget);
    expect(find.textContaining('صفة الغرفة: standard ← vip'), findsOneWidget);
    expect(
      find.textContaining('سعر الساعة: 60.00 EGP ← 80.00 EGP'),
      findsOneWidget,
    );
    expect(
      find.textContaining('الإجمالي: تم التعيين إلى 60.00 EGP'),
      findsOneWidget,
    );
    expect(
      find.textContaining('سعر الشراء: 3.00 EGP ← 3.50 EGP'),
      findsOneWidget,
    );
    expect(
      find.textContaining('سعر البيع: 5.00 EGP ← 6.00 EGP'),
      findsOneWidget,
    );

    // لا أسماء مفاتيح خام في أي صف.
    for (final raw in <String>[
      'total_amount_piasters',
      'play_amount_piasters',
      'extras_amount_piasters',
      'device_type',
      'room_class',
      'hourly_rate_piasters',
      'purchase_price_piasters',
      'sale_price_piasters',
    ]) {
      expect(find.textContaining(raw), findsNothing);
    }

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}
