import 'session_status.dart';
import 'session_type.dart';

/// جلسة لعب على جهاز واحد، بسعر محفوظ وقت التشغيل.
/// كل المبالغ داخل الجلسة بالأقروش.
class Session {
  const Session({
    required this.id,
    required this.partitionId,
    required this.sessionType,
    required this.status,
    required this.startedAt,
    required this.rateSnapshot,
    required this.roundingSnapshot,
    required this.minMinutesSnapshot,
    required this.minAmountSnapshot,
    required this.pausedSeconds,
    required this.playAmount,
    required this.extrasAmount,
    required this.discountAmount,
    required this.totalAmount,
    required this.playersCount,
    this.employeeId,
    this.endedAt,
    this.pausedAt,
    this.fixedMinutes,
    this.fixedAmount,
    this.invoiceId,
    this.customerName,
    this.customerMobile,
    this.updatedAt,
  });

  final int id;
  final int partitionId;
  final int? employeeId;
  final SessionType sessionType;
  final SessionStatus status;
  final DateTime startedAt;
  final DateTime? endedAt;
  final DateTime? pausedAt;
  final int pausedSeconds;

  /// المدة المحددة مسبقًا للجلسة الثابتة — ما بعدها وقت إضافي ببلوكات،
  /// لا وقف للحساب.
  final int? fixedMinutes;

  /// سعر الجلسة الثابتة بالأقروش — سعر المدة المحجوزة، بلا زيادة.
  final int? fixedAmount;

  /// السعر المحفوظ داخل الجلسة — لا يغيّره تعديل الأسعار لاحقًا.
  final int rateSnapshot;
  final String roundingSnapshot;
  final int minMinutesSnapshot;
  final int minAmountSnapshot;

  final int playAmount;
  final int extrasAmount;
  final int discountAmount;
  final int totalAmount;
  final int playersCount;
  final int? invoiceId;
  final String? customerName;

  /// جوال العميل — يربط الجلسة بعميل برنامج الولاء.
  final String? customerMobile;
  final DateTime? updatedAt;

  bool get isActive =>
      status == SessionStatus.running || status == SessionStatus.paused;

  /// هل هذه جلسة بمدة وسعر محددين مسبقًا؟
  bool get isFixed => fixedMinutes != null && fixedMinutes! > 0;

  factory Session.fromMap(Map<String, Object?> map) => Session(
        id: map['id'] as int,
        partitionId: map['partition_id'] as int,
        employeeId: map['employee_id'] as int?,
        sessionType: SessionType.fromName(map['session_type'] as String),
        status: SessionStatus.fromName(map['status'] as String? ?? 'running'),
        startedAt: DateTime.parse(map['started_at'] as String),
        endedAt: map['ended_at'] == null
            ? null
            : DateTime.parse(map['ended_at'] as String),
        pausedAt: map['paused_at'] == null
            ? null
            : DateTime.parse(map['paused_at'] as String),
        pausedSeconds: (map['paused_seconds'] as int? ?? 0),
        fixedMinutes: map['fixed_minutes'] as int?,
        fixedAmount: map['fixed_amount'] as int?,
        rateSnapshot: map['rate_snapshot'] as int,
        roundingSnapshot: map['rounding_snapshot'] as String,
        minMinutesSnapshot: (map['min_minutes_snapshot'] as int? ?? 0),
        minAmountSnapshot: (map['min_amount_snapshot'] as int? ?? 0),
        playAmount: (map['play_amount'] as int? ?? 0),
        extrasAmount: (map['extras_amount'] as int? ?? 0),
        discountAmount: (map['discount_amount'] as int? ?? 0),
        totalAmount: (map['total_amount'] as int? ?? 0),
        playersCount: (map['players_count'] as int? ?? 1),
        invoiceId: map['invoice_id'] as int?,
        customerName: map['customer_name'] as String?,
        customerMobile: map['customer_mobile'] as String?,
        updatedAt: map['updated_at'] == null
            ? null
            : DateTime.parse(map['updated_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'partition_id': partitionId,
        'employee_id': employeeId,
        'session_type': sessionType.name,
        'status': status.name,
        'started_at': startedAt.toIso8601String(),
        'ended_at': endedAt?.toIso8601String(),
        'paused_at': pausedAt?.toIso8601String(),
        'paused_seconds': pausedSeconds,
        'fixed_minutes': fixedMinutes,
        'fixed_amount': fixedAmount,
        'rate_snapshot': rateSnapshot,
        'rounding_snapshot': roundingSnapshot,
        'min_minutes_snapshot': minMinutesSnapshot,
        'min_amount_snapshot': minAmountSnapshot,
        'play_amount': playAmount,
        'extras_amount': extrasAmount,
        'discount_amount': discountAmount,
        'total_amount': totalAmount,
        'players_count': playersCount,
        'invoice_id': invoiceId,
        'customer_name': customerName,
        'customer_mobile': customerMobile,
        'updated_at': updatedAt?.toIso8601String(),
      };
}
