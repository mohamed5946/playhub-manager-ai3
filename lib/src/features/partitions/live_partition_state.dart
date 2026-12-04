import '../../data/models/partition.dart';
import '../../data/models/session.dart';

/// حالة حيّة لوحدة Partition: الجلسة الجارية والمبالغ اللحظية.
/// المبالغ كلها بالأقروش.
class LivePartitionState {
  const LivePartitionState({
    required this.partition,
    this.session,
    this.elapsed = Duration.zero,
    this.playAmount = 0,
    this.basePlayAmount = 0,
    this.overtimeMinutes = 0,
    this.overtimeAmount = 0,
    this.isOvertime = false,
    this.extrasAmount = 0,
  });

  final Partition partition;
  final Session? session;
  final Duration elapsed;
  final int playAmount;

  /// السعر الأساسي للجلسة — بلا وقت إضافي.
  final int basePlayAmount;

  /// دقائق الوقت الإضافي بعد المدة المحجوزة (0 للجلسة المفتوحة).
  final int overtimeMinutes;

  /// مبلغ الوقت الإضافي المتراكم بالأقروش (0 لو لا يوجد).
  final int overtimeAmount;

  /// تجاوزت الجلسة الثابتة مدتها المحجوزة — تستمر وتتراكم الزيادة.
  final bool isOvertime;

  final int extrasAmount;

  bool get hasSession => session != null;

  /// إجمالي الفاتورة الحالية: لعب + طلبات.
  int get totalAmount => playAmount + extrasAmount;
}
