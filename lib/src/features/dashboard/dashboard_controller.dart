import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';

/// أرقام لوحة التحكم — المبالغ بالأقروش.
class DashboardStats {
  const DashboardStats({
    required this.todayRevenue,
    required this.todayInvoices,
    required this.activeSessions,
    required this.totalPartitions,
    required this.availablePartitions,
  });

  final int todayRevenue;
  final int todayInvoices;
  final int activeSessions;
  final int totalPartitions;
  final int availablePartitions;

  /// نسبة الإشغال = الجلسات الشغالة ÷ عدد الوحدات المفعلة.
  double get occupancyPercent {
    if (totalPartitions <= 0) {
      return 0;
    }
    return activeSessions / totalPartitions * 100;
  }
}

/// يحسب أرقام لوحة التحكم ويحدّثها دوريًا.
class DashboardController extends AsyncNotifier<DashboardStats> {
  @override
  Future<DashboardStats> build() async {
    final timer = Timer.periodic(const Duration(seconds: 20), (_) => refresh());
    ref.onDispose(timer.cancel);
    return _load();
  }

  Future<DashboardStats> _load() async {
    final now = DateTime.now();
    final revenue =
        await ref.read(invoiceRepositoryProvider).revenueForDay(now);
    final invoices = await ref.read(invoiceRepositoryProvider).listRecent(
          limit: 200,
        );
    final todayCount = invoices
        .where((invoice) =>
            invoice.createdAt.year == now.year &&
            invoice.createdAt.month == now.month &&
            invoice.createdAt.day == now.day)
        .length;
    final sessions = await ref.read(sessionRepositoryProvider).activeSessions();
    final partitions = await ref.read(partitionRepositoryProvider).listAll();
    final active = partitions
        .where((partition) => partition.status.name != 'disabled')
        .length;
    final available = partitions
        .where((partition) => partition.status.name == 'available')
        .length;

    return DashboardStats(
      todayRevenue: revenue,
      todayInvoices: todayCount,
      activeSessions: sessions.length,
      totalPartitions: active,
      availablePartitions: available,
    );
  }

  Future<void> refresh() async {
    state = AsyncValue<DashboardStats>.data(await _load());
  }
}

final dashboardProvider =
    AsyncNotifierProvider<DashboardController, DashboardStats>(
        DashboardController.new);
