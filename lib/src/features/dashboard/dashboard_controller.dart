import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers.dart';

/// عملية حديثة تظهر في «آخر العمليات» — جلسة أو طلبات، بالمبلغ والتاريخ.
class RecentOperation {
  const RecentOperation({
    required this.label,
    required this.amount,
    required this.createdAt,
    required this.isOrder,
  });

  /// مثال: «جلسة — الجهاز 1» أو «طلبات — فاتورة INV-00001».
  final String label;

  /// المبلغ بالأقروش.
  final int amount;

  final DateTime createdAt;

  /// true عندما تكون العملية طلبات بلا لعب.
  final bool isOrder;
}

/// أرقام لوحة التحكم — المبالغ بالأقروش.
class DashboardStats {
  const DashboardStats({
    required this.todayRevenue,
    required this.todayInvoices,
    required this.activeSessions,
    required this.totalPartitions,
    required this.availablePartitions,
    required this.todayExtras,
    required this.yesterdayRevenue,
    required this.yesterdayExtras,
    required this.yesterdayInvoices,
    required this.maintenanceCount,
    required this.disabledCount,
    required this.hourlyBuckets,
    required this.recentOperations,
  });

  final int todayRevenue;
  final int todayInvoices;
  final int activeSessions;
  final int totalPartitions;
  final int availablePartitions;

  /// إيراد الطلبات والإضافات اليوم بالأقروش.
  final int todayExtras;

  /// إيراد أمس بالأقروش — لحساب نسبة التغيّر.
  final int yesterdayRevenue;

  /// إيراد طلبات أمس بالأقروش.
  final int yesterdayExtras;

  /// عدد فواتير أمس — لحساب نسبة تغيّر الجلسات.
  final int yesterdayInvoices;

  /// عدد الأجهزة في الصيانة.
  final int maintenanceCount;

  /// عدد الأجهزة المعطلة.
  final int disabledCount;

  /// عدد العمليات اليوم في كل فترة ساعتين (12 فترة تبدأ من 00:00).
  final List<int> hourlyBuckets;

  /// أحدث 3 عمليات (جلسات/طلبات).
  final List<RecentOperation> recentOperations;

  /// نسبة الإشغال = الجلسات الشغالة ÷ عدد الوحدات المفعلة.
  double get occupancyPercent {
    if (totalPartitions <= 0) {
      return 0;
    }
    return activeSessions / totalPartitions * 100;
  }

  /// عدد الأجهزة قيد التشغيل.
  int get runningCount => activeSessions;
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
    final todayStart = DateTime(now.year, now.month, now.day);
    final yesterdayStart = todayStart.subtract(const Duration(days: 1));
    final invoiceRepo = ref.read(invoiceRepositoryProvider);
    final sessionRepo = ref.read(sessionRepositoryProvider);
    final partitionRepo = ref.read(partitionRepositoryProvider);

    final revenue = await invoiceRepo.revenueForDay(now);
    final yesterdayRevenue = await invoiceRepo.revenueForDay(yesterdayStart);
    final invoices = await invoiceRepo.listRecent(limit: 200);
    final todayInvoices = invoices.where(
      (invoice) =>
          invoice.createdAt.year == now.year &&
          invoice.createdAt.month == now.month &&
          invoice.createdAt.day == now.day,
    ).toList();
    final yesterdayInvoices = invoices.where(
      (invoice) =>
          invoice.createdAt.year == yesterdayStart.year &&
          invoice.createdAt.month == yesterdayStart.month &&
          invoice.createdAt.day == yesterdayStart.day,
    ).toList();
    final todayExtras = todayInvoices.fold<int>(
      0,
      (sum, invoice) => sum + invoice.extrasAmount + invoice.additionalAmount,
    );
    final yesterdayExtras = yesterdayInvoices.fold<int>(
      0,
      (sum, invoice) => sum + invoice.extrasAmount + invoice.additionalAmount,
    );

    final sessions = await sessionRepo.activeSessions();
    final partitions = await partitionRepo.listAll();
    final active = partitions
        .where((partition) => partition.status.name != 'disabled')
        .length;
    final available = partitions
        .where((partition) => partition.status.name == 'available')
        .length;
    final maintenance = partitions
        .where((partition) => partition.status.name == 'maintenance')
        .length;
    final disabled = partitions
        .where((partition) => partition.status.name == 'disabled')
        .length;

    // فترات الإشغال اليوم: فاتورة منتهية أو جلسة بدأت اليوم، كل ساعتين.
    final buckets = List<int>.filled(12, 0);
    for (final invoice in todayInvoices) {
      buckets[invoice.createdAt.hour ~/ 2]++;
    }
    for (final session in sessions) {
      if (session.startedAt.year == now.year &&
          session.startedAt.month == now.month &&
          session.startedAt.day == now.day) {
        buckets[session.startedAt.hour ~/ 2]++;
      }
    }

    // أحدث العمليات مع اسم الجهاز — من الجلسات الأخيرة.
    final recentSessions = await sessionRepo.recent(limit: 50);
    final sessionToPartition = <int, int>{
      for (final session in recentSessions) session.id: session.partitionId,
    };
    final partitionNames = <int, String>{
      for (final partition in partitions) partition.id: partition.name,
    };
    final recentOperations = invoices.take(3).map((invoice) {
      final partitionId = invoice.sessionId == null
          ? null
          : sessionToPartition[invoice.sessionId];
      final partitionName =
          partitionId == null ? null : partitionNames[partitionId];
      final isOrder = invoice.playAmount == 0 && invoice.extrasAmount > 0;
      final label = isOrder
          ? 'طلبات — فاتورة ${invoice.invoiceNumber}'
          : partitionName == null
              ? 'فاتورة ${invoice.invoiceNumber}'
              : 'جلسة — $partitionName';
      return RecentOperation(
        label: label,
        amount: invoice.totalAmount,
        createdAt: invoice.createdAt,
        isOrder: isOrder,
      );
    }).toList();

    return DashboardStats(
      todayRevenue: revenue,
      todayInvoices: todayInvoices.length,
      activeSessions: sessions.length,
      totalPartitions: active,
      availablePartitions: available,
      todayExtras: todayExtras,
      yesterdayRevenue: yesterdayRevenue,
      yesterdayExtras: yesterdayExtras,
      yesterdayInvoices: yesterdayInvoices.length,
      maintenanceCount: maintenance,
      disabledCount: disabled,
      hourlyBuckets: buckets,
      recentOperations: recentOperations,
    );
  }

  Future<void> refresh() async {
    state = AsyncValue<DashboardStats>.data(await _load());
  }
}

final dashboardProvider =
    AsyncNotifierProvider<DashboardController, DashboardStats>(
        DashboardController.new);
