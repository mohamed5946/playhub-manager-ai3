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
    this.extrasAmount = 0,
    this.fixedTimeEnded = false,
  });

  final Partition partition;
  final Session? session;
  final Duration elapsed;
  final int playAmount;
  final int extrasAmount;

  /// انتهت المدة المحددة للجلسة الثابتة — الحساب وقف عند هذا الحد.
  final bool fixedTimeEnded;

  bool get hasSession => session != null;

  /// إجمالي الفاتورة الحالية: لعب + طلبات.
  int get totalAmount => playAmount + extrasAmount;
}
