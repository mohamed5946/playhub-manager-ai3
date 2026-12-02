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
  const SessionActionResult({required this.success, this.message});

  final bool success;
  final String? message;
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

      final employeeId = ref.read(authControllerProvider).valueOrNull?.user?.id;
      await ref.read(sessionRepositoryProvider).startSession(
            partitionId: partitionId,
            employeeId: employeeId,
            sessionType: sessionType,
            effectiveRate: rate,
            config: config,
            players: players,
            fixedMinutes: fixedMinutes,
            fixedAmount: fixedAmount,
            customerName: customerName,
          );

      await ref.read(auditServiceProvider).record(
            action: 'بدء جلسة',
            actor:
                ref.read(authControllerProvider).valueOrNull?.user?.username ??
                    '—',
            entityType: 'session',
            entityId: partitionId,
            details:
                'النوع: ${sessionType.label} — اللاعبين: $players — السعر: ${Money.format(rate)} / ساعة',
          );
      await ref.read(liveSessionsProvider.notifier).reload();
      return const SessionActionResult(success: true);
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
    await ref.read(sessionRepositoryProvider).pause(sessionId);
    await ref.read(liveSessionsProvider.notifier).reload();
  }

  /// استكمال العدّاد.
  Future<void> resume(int sessionId) async {
    await ref.read(sessionRepositoryProvider).resume(sessionId);
    await ref.read(liveSessionsProvider.notifier).reload();
  }
}

final sessionActionsProvider = NotifierProvider<SessionActionsController, void>(
    SessionActionsController.new);
