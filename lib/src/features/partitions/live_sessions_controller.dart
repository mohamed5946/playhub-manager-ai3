import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/partition.dart';
import '../../data/models/rounding_mode.dart';
import '../../data/models/session.dart';
import '../../providers.dart';
import 'live_partition_state.dart';

/// يتابع كل الوحدات الحيّة ويحدّث العدّاد والمبالغ كل ثانية.
class LiveSessionsController
    extends Notifier<AsyncValue<List<LivePartitionState>>> {
  List<Partition> _partitions = <Partition>[];

  List<Session> _sessions = <Session>[];

  Map<int, int> _extras = <int, int>{};

  int _syncCounter = 0;

  @override
  AsyncValue<List<LivePartitionState>> build() {
    final timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    ref.onDispose(timer.cancel);
    _load();
    return const AsyncValue<List<LivePartitionState>>.loading();
  }

  Future<void> _load() async {
    final partitions = await ref.read(partitionRepositoryProvider).listAll();
    final sessions = await ref.read(sessionRepositoryProvider).activeSessions();
    final orders = await ref.read(orderRepositoryProvider).totalsForSessions(
          sessions.map((session) => session.id).toList(),
        );
    _partitions = partitions;
    _sessions = sessions;
    _extras = orders;
    state = AsyncValue<List<LivePartitionState>>.data(_compose());
  }

  /// إعادة تحميل البيانات بعد أي تغيير (بدء جلسة، إضافة صنف، إنهاء...).
  Future<void> reload() => _load();

  void _tick() {
    final current = state.valueOrNull;
    if (current == null) {
      return;
    }
    _syncCounter++;
    if (_syncCounter % 30 == 0) {
      ref.read(sessionRepositoryProvider).syncLiveAmounts();
    }
    state = AsyncValue<List<LivePartitionState>>.data(_compose());
  }

  List<LivePartitionState> _compose() {
    final pricing = ref.read(pricingServiceProvider);
    final sessionsByPartition = <int, Session>{
      for (final session in _sessions) session.partitionId: session,
    };

    return _partitions.map((partition) {
      final session = sessionsByPartition[partition.id];
      if (session == null) {
        return LivePartitionState(partition: partition);
      }
      final charge = pricing.charge(
        startedAt: session.startedAt,
        now: DateTime.now(),
        effectiveHourlyRate: session.rateSnapshot,
        roundingMode: RoundingMode.fromName(session.roundingSnapshot),
        minMinutes: session.minMinutesSnapshot,
        minAmount: session.minAmountSnapshot,
        pausedSeconds: session.pausedSeconds,
        pausedAt: session.pausedAt,
        fixedMinutes: session.fixedMinutes,
        fixedAmount: session.fixedAmount,
      );
      return LivePartitionState(
        partition: partition,
        session: session,
        elapsed: charge.elapsed,
        playAmount: charge.playAmount,
        basePlayAmount: charge.basePlayAmount,
        overtimeMinutes: charge.overtimeMinutes,
        overtimeAmount: charge.overtimeAmountPiasters,
        isOvertime: charge.isOvertime,
        extrasAmount: _extras[session.id] ?? 0,
      );
    }).toList();
  }
}

final liveSessionsProvider = NotifierProvider<LiveSessionsController,
    AsyncValue<List<LivePartitionState>>>(
  LiveSessionsController.new,
);
