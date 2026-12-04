import 'payment_method.dart';

/// فاتورة مكتملة لا تُحذف. كل المبالغ بالأقروش.
class Invoice {
  const Invoice({
    required this.id,
    required this.invoiceNumber,
    required this.playAmount,
    required this.extrasAmount,
    required this.additionalAmount,
    required this.discountAmount,
    required this.totalAmount,
    required this.paymentMethod,
    required this.cashAmount,
    required this.electronicAmount,
    required this.createdAt,
    this.sessionId,
    this.employeeId,
    this.discountReason,
    this.customerName,
    this.tenderedAmount,
    this.durationMinutes,
  });

  final int id;
  final String invoiceNumber;
  final int? sessionId;
  final int? employeeId;

  /// مبلغ اللعب بالأقروش.
  final int playAmount;

  /// إجمالي الطلبات بالأقروش.
  final int extrasAmount;

  /// إضافات بالأقروش.
  final int additionalAmount;

  /// الخصم بالأقروش.
  final int discountAmount;

  /// الإجمالي بالأقروش.
  final int totalAmount;

  final PaymentMethod paymentMethod;

  /// المدفوع نقديًا بالأقروش.
  final int cashAmount;

  /// المدفوع إلكترونيًا بالأقروش.
  final int electronicAmount;

  /// المبلغ المقدَّم نقدًا بالأقروش — لحساب الباقي للعميل.
  /// NULL للفواتير القديمة وللدفع غير النقدي.
  final int? tenderedAmount;

  /// الدقائق المحاسَب عليها في الفاتورة — تُحفظ لحظة الإصدار.
  /// NULL للفواتير القديمة (تُشتق من الجلسة عند العرض).
  final int? durationMinutes;

  /// الباقي للعميل بالأقروش (0 لو لا يوجد).
  int get changeDue {
    final tendered = tenderedAmount;
    if (tendered == null) {
      return 0;
    }
    final change = tendered - totalAmount;
    return change > 0 ? change : 0;
  }

  /// ما دُفع فعلًا: النقدي + الإلكتروني.
  int get paidAmount => cashAmount + electronicAmount;

  /// ما بقي على العميل بعد الدفع (0 لو اكتمل الدفع).
  int get remainingAmount {
    final remaining = totalAmount - paidAmount;
    return remaining > 0 ? remaining : 0;
  }

  final String? discountReason;
  final String? customerName;
  final DateTime createdAt;

  factory Invoice.fromMap(Map<String, Object?> map) => Invoice(
        id: map['id'] as int,
        invoiceNumber: map['invoice_number'] as String,
        sessionId: map['session_id'] as int?,
        employeeId: map['employee_id'] as int?,
        playAmount: map['play_amount'] as int,
        extrasAmount: map['extras_amount'] as int,
        additionalAmount: map['additional_amount'] as int,
        discountAmount: map['discount_amount'] as int,
        totalAmount: map['total_amount'] as int,
        paymentMethod:
            PaymentMethod.fromName(map['payment_method'] as String? ?? 'cash'),
        cashAmount: map['cash_amount'] as int,
        electronicAmount: map['electronic_amount'] as int,
        tenderedAmount: map['tendered_amount'] as int?,
        durationMinutes: map['duration_minutes'] as int?,
        discountReason: map['discount_reason'] as String?,
        customerName: map['customer_name'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'invoice_number': invoiceNumber,
        'session_id': sessionId,
        'employee_id': employeeId,
        'play_amount': playAmount,
        'extras_amount': extrasAmount,
        'additional_amount': additionalAmount,
        'discount_amount': discountAmount,
        'total_amount': totalAmount,
        'payment_method': paymentMethod.name,
        'cash_amount': cashAmount,
        'electronic_amount': electronicAmount,
        'tendered_amount': tenderedAmount,
        'duration_minutes': durationMinutes,
        'discount_reason': discountReason,
        'customer_name': customerName,
        'created_at': createdAt.toIso8601String(),
      };
}
