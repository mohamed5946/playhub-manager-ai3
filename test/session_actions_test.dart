import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/session_status.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/repositories/session_repository.dart';
import 'package:playhub_manager/src/data/repositories/settings_repository.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';
import 'package:playhub_manager/src/features/partitions/session_actions_controller.dart';
import 'package:playhub_manager/src/providers.dart';

import 'helpers/test_fixtures.dart';

void main() {
  late TestFixtures fixture;
  late ProviderContainer container;
  late SessionRepository sessions;

  setUp(() async {
    fixture = await TestFixtures.create();
    container = ProviderContainer(
      overrides: <Override>[
        appDatabaseProvider.overrideWithValue(fixture.database),
      ],
    );
    sessions = SessionRepository(
      appDatabase: fixture.database,
      pricing: const PricingService(),
    );
  });

  tearDown(() async {
    container.dispose();
    await fixture.close();
  });

  Future<int> startPayg() async {
    final partitions = await fixture.partitions();
    return sessions.startSession(
      partitionId: partitions.first.id,
      employeeId: null,
      sessionType: SessionType.payAsYouPlay,
      effectiveRate: 6000,
      config: testPricing(),
    );
  }

  test('جلسة ثابتة بسعر أقل من الحد الأدنى تُرفض قبل أي كتابة', () async {
    await SettingsRepository(fixture.database)
        .savePricing(testPricing(minAmount: 5000));
    final partitions = await fixture.partitions();
    final controller = container.read(sessionActionsProvider.notifier);

    final result = await controller.start(
      partitionId: partitions.first.id,
      sessionType: SessionType.fixed,
      fixedMinutes: 60,
      fixedAmount: 100,
    );

    expect(result.success, isFalse);
    expect(result.message, contains('الحد الأدنى'));
    // لم تبدأ أي جلسة على الوحدة.
    expect(
      await sessions.activeForPartition(partitions.first.id),
      isNull,
    );
  });

  test('جلسة ثابتة بلا مدة أو بلا سعر تُرفض', () async {
    final partitions = await fixture.partitions();
    final controller = container.read(sessionActionsProvider.notifier);

    final noMinutes = await controller.start(
      partitionId: partitions.first.id,
      sessionType: SessionType.fixed,
      fixedAmount: 6000,
    );
    expect(noMinutes.success, isFalse);

    final noAmount = await controller.start(
      partitionId: partitions.first.id,
      sessionType: SessionType.fixed,
      fixedMinutes: 60,
    );
    expect(noAmount.success, isFalse);
  });

  test('بدء جلسة ناجح يعيد معرّف الجلسة', () async {
    final partitions = await fixture.partitions();
    final controller = container.read(sessionActionsProvider.notifier);

    final result = await controller.start(
      partitionId: partitions.first.id,
      sessionType: SessionType.payAsYouPlay,
    );

    expect(result.success, isTrue);
    expect(result.sessionId, isNotNull);
    final session = await sessions.findById(result.sessionId!);
    expect(session?.status, SessionStatus.running);
  });

  test('الإيقاف والاستكمال متكرران بلا أثر — الضغطة الثانية لا تحرّك شيئًا',
      () async {
    final sessionId = await startPayg();
    final controller = container.read(sessionActionsProvider.notifier);

    await controller.pause(sessionId);
    final pausedOnce = (await sessions.findById(sessionId))!;
    expect(pausedOnce.status, SessionStatus.paused);
    final pausedAt = pausedOnce.pausedAt;
    expect(pausedAt, isNotNull);

    await controller.pause(sessionId);
    final pausedTwice = (await sessions.findById(sessionId))!;
    expect(pausedTwice.status, SessionStatus.paused);
    expect(pausedTwice.pausedAt, pausedAt);

    await controller.resume(sessionId);
    final resumedOnce = (await sessions.findById(sessionId))!;
    expect(resumedOnce.status, SessionStatus.running);

    await controller.resume(sessionId);
    final resumedTwice = (await sessions.findById(sessionId))!;
    expect(resumedTwice.status, SessionStatus.running);
  });
}
