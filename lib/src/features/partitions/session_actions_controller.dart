import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../../data/models/diagnostics_entry.dart';
import '../../data/models/partition_status.dart';
import '../../data/models/session_type.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import 'live_sessions_controller.dart';

/// نتائج تنفيذ إجراء على جلسة.
class SessionActionResult {
  const SessionActionResult({required this.success, this.message, this.sessionId});

  final bool success;
  final String? message;

  /// معرّف الجلسة المنشأة عند نجاح البدء.
  final int? sessionId;
}

/// إجراءات الجلسات: بدء، إيقاف مؤقت، استكمال.
class SessionActionsController extends Notifier<void> {
  @override
  void build() {}

  /// يبدأ جلسة جديدة على وحدة متاحة.
  Future<SessionActionResult> start({
    required int partitionId,
    required SessionType sessionType,
    int players = 1,
    int? fixedMinutes,
    int? fixedAmount,
    String? customerName,
    String? customerMobile,
  }) async {
    final diagnostics = ref.read(diagnosticsServiceProvider);
    try {
      final partition =
          await ref.read(partitionRepositoryProvider).findById(partitionId);
      if (partition == null) {
        return const SessionActionResult(
          success: false,
          message: 'الوحدة غير موجودة',
        );
      }
      if (partition.status != PartitionStatus.available) {
        return SessionActionResult(
          success: false,
          message: 'الوحدة غير متاحة: ${partition.status.label}',
        );
      }

      final config = await ref.read(settingsRepositoryProvider).loadPricing();
      final rate = ref.read(pricingServiceProvider).effectiveHourlyRate(
            config: config,
            sessionType: sessionType,
            roomClass: partition.roomClass,
            partitionHourlyRate: partition.hourlyRate,
            players: players,
          );
      if (rate <= 0) {
        return const SessionActionResult(
          success: false,
          message: 'حدّد سعر الساعة من الإعدادات قبل بدء الجلسة',
        );
      }

      // الجلسة الثابتة بلا مدة أو سعر غير صالحين لا تبدأ أبدًا (W-12).
      if (sessionType == SessionType.fixed) {
        if (fixedMinutes == null || fixedMinutes < 1) {
          return const SessionActionResult(
            success: false,
            message: 'حدّد المدة المحددة للجلسة الثابتة (دقيقة على الأقل)',
          );
        }
        if (fixedAmount == null || fixedAmount <= 0) {
          return const SessionActionResult(
            success: false,
            message: 'حدّد سعر المدة للجلسة الثابتة',
          );
        }
        if (fixedAmount < config.minAmount) {
          return SessionActionResult(
            success: false,
            message:
                'سعر المدة أقل من الحد الأدنى (${Money.format(config.minAmount)})',
          );
        }
      }

      final employeeId = ref.read(authControllerProvider).valueOrNull?.user?.id;
      final database = ref.read(appDatabaseProvider).database;
      final sessionId = await database.transaction((txn) async {
        final id = await ref.read(sessionRepositoryProvider).startSession(
              partitionId: partitionId,
              employeeId: employeeId,
              sessionType: sessionType,
              effectiveRate: rate,
              config: config,
              players: players,
              fixedMinutes: fixedMinutes,
              fixedAmount: fixedAmount,
              customerName: customerName,
              customerMobile: customerMobile,
              executor: txn,
            );
        // جوال العميل يسجّل زيارة في برنامج الولاء — في المعاملة
        // نفسها حتى لا تُحفظ جلسة بلا زيارتها.
        if (customerMobile != null && customerMobile.trim().isNotEmpty) {
          await ref.read(customerRepositoryProvider).recordVisit(
                mobile: customerMobile,
                name: customerName,
                executor: txn,
              );
        }
        await ref.read(auditServiceProvider).record(
              action: 'بدء جلسة',
              entityType: 'session',
              entityId: id,
              details:
                  'النوع: ${sessionType.label} — اللاعبين: $players — السعر: ${Money.format(rate)} / ساعة',
              executor: txn,
            );
        return id;
      });
      await ref.read(liveSessionsProvider.notifier).reload();
      return SessionActionResult(success: true, sessionId: sessionId);
    } catch (error) {
      await diagnostics.log(
        level: DiagnosticsLevel.error,
        category: 'session',
        message: 'فشل بدء الجلسة',
        details: error.toString(),
      );
      return SessionActionResult(
        success: false,
        message: 'تعذّر بدء الجلسة: $error',
      );
    }
  }

  /// إيقاف مؤقت للعدّاد.
  Future<void> pause(int sessionId) async {
    final database = ref.read(appDatabaseProvider).database;
    await database.transaction((txn) async {
      await ref
          .read(sessionRepositoryProvider)
          .pause(sessionId, executor: txn);
      await ref.read(auditServiceProvider).record(
            action: 'إيقاف مؤقت',
            entityType: 'session',
            entityId: sessionId,
            details: 'إيقاف مؤقت للعدّاد',
            beforeJson: const <String, Object?>{'status': 'running'},
            afterJson: const <String, Object?>{'status': 'paused'},
            executor: txn,
          );
    });
    await ref.read(liveSessionsProvider.notifier).reload();
  }

  /// استكمال العدّاد.
  Future<void> resume(int sessionId) async {
    final database = ref.read(appDatabaseProvider).database;
    await database.transaction((txn) async {
      await ref
          .read(sessionRepositoryProvider)
          .resume(sessionId, executor: txn);
      await ref.read(auditServiceProvider).record(
            action: 'استئناف',
            entityType: 'session',
            entityId: sessionId,
            details: 'استكمال العدّاد بعد الإيقاف',
            beforeJson: const <String, Object?>{'status': 'paused'},
            afterJson: const <String, Object?>{'status': 'running'},
            executor: txn,
          );
    });
    await ref.read(liveSessionsProvider.notifier).reload();
  }
}

final sessionActionsProvider = NotifierProvider<SessionActionsController, void>(
    SessionActionsController.new);
