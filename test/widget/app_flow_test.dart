import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/app/playhub_app.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/data/models/pricing_config.dart';
import 'package:playhub_manager/src/data/models/user.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/repositories/partition_repository.dart';
import 'package:playhub_manager/src/data/repositories/user_repository.dart';
import 'package:playhub_manager/src/providers.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  /// ضخّ زمن الاختبار مع مرور وقت حقيقي — تشفير Argon2id يحتاج وقتًا فعليًا.
  Future<void> settle(WidgetTester tester, {int rounds = 8}) async {
    for (var round = 0; round < rounds; round++) {
      await tester.pump(const Duration(milliseconds: 250));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
    }
  }

  testWidgets('أول تشغيل يفتح شاشة الإعداد الأولي', (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final database = await AppDatabase.openInMemory();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
        ],
        child: const PlayHubApp(),
      ),
    );
    await settle(tester);

    expect(find.text('الإعداد الأول للبرنامج'), findsOneWidget);
    expect(find.text('إنشاء باسورد الأدمن'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('بعد الإعداد الأولي ينشأ الأدمن وأربعة Partitions',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final database = await AppDatabase.openInMemory();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
        ],
        child: const PlayHubApp(),
      ),
    );
    await settle(tester);

    // الخطوة الأولى: باسورد الأدمن.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'باسورد الأدمن').first,
      'Admin-2026',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'تأكيد باسورد الأدمن').first,
      'Admin-2026',
    );
    await tester.tap(find.text('التالي'));
    await settle(tester, rounds: 4);

    // الخطوة الثانية: عدد الـ Partitions وسعر الساعة.
    expect(find.text('عدد الـ Partitions التي يبدأ بها المحل'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'سعر ساعة اللعب الفردي (EGP)').first,
      '60',
    );
    await tester.tap(find.text('التالي'));
    await settle(tester, rounds: 4);

    // الخطوة الثالثة: حساب المالك.
    expect(find.text('حساب المالك'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'اسم مستخدم المالك').first,
      'owner',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'كلمة مرور المالك').first,
      'Owner-2026',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'تأكيد كلمة مرور المالك').first,
      'Owner-2026',
    );
    // الخطوة الرابعة (v1.0.6، بند 17): أكواد الاستعادة — الكود
    // المتغيّر يُعرض مرة واحدة، والكود الرئيسي اختياري.
    await tester.tap(find.text('التالي'));
    await settle(tester, rounds: 4);

    expect(find.text('أكواد استعادة كلمة المرور'), findsOneWidget);
    expect(find.byKey(const Key('variable-recovery-code')), findsOneWidget);
    await tester.tap(find.text('إنهاء الإعداد'));

    final users = UserRepository(database);
    User? owner;
    for (var round = 0; round < 40; round++) {
      await settle(tester, rounds: 1);
      owner = await tester.runAsync<User?>(() => users.findByUsername('owner'));
      if (owner != null) {
        break;
      }
    }

    expect(owner, isNotNull);
    expect(owner!.role.name, 'owner');

    final partitions = await PartitionRepository(database).listAll();
    expect(partitions.length, 4);
    expect(partitions.first.name, 'Partition 1');

    final pricing = await tester.runAsync<PricingConfig?>(
      () => const PricingConfigReader().read(database),
    );
    expect(pricing?.baseHourlyRate, 6000);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}

/// قارئ مساعد لقواعد التسعير بعد الإعداد.
class PricingConfigReader {
  const PricingConfigReader();

  Future<PricingConfig> read(AppDatabase database) async {
    final settings = SettingsRepository(database);
    return settings.loadPricing();
  }
}
