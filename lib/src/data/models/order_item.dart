/// صنف مضاف إلى فاتورة جلسة — يحتفظ بسعره وقت البيع (بالأقروش).
class OrderItem {
  const OrderItem({
    required this.id,
    required this.sessionId,
    required this.productName,
    required this.category,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
    required this.isRemoved,
    required this.createdAt,
    this.productId,
    this.removedReason,
    this.addedByUserId,
    this.removedByUserId,
  });

  final int id;
  final int sessionId;
  final int? productId;
  final String productName;
  final String category;

  /// سعر الوحدة بالأقروش وقت البيع.
  final int unitPrice;

  final int quantity;

  /// إجمالي السطر بالأقروش.
  final int lineTotal;

  /// حذف ناعم لسطر طلب من جلسة مفتوحة.
  final bool isRemoved;

  final String? removedReason;

  /// من أضاف السطر / من حذفه — null للسطور القديمة (قبل v4).
  final int? addedByUserId;
  final int? removedByUserId;

  final DateTime createdAt;

  factory OrderItem.fromMap(Map<String, Object?> map) => OrderItem(
        id: map['id'] as int,
        sessionId: map['session_id'] as int,
        productId: map['product_id'] as int?,
        productName: map['product_name'] as String,
        category: map['category'] as String? ?? '',
        unitPrice: map['unit_price'] as int,
        quantity: map['quantity'] as int,
        lineTotal: map['line_total'] as int,
        isRemoved: (map['is_removed'] as int? ?? 0) == 1,
        removedReason: map['removed_reason'] as String?,
        addedByUserId: map['added_by_user_id'] as int?,
        removedByUserId: map['removed_by_user_id'] as int?,
        createdAt: DateTime.parse(map['created_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'session_id': sessionId,
        'product_id': productId,
        'product_name': productName,
        'category': category,
        'unit_price': unitPrice,
        'quantity': quantity,
        'line_total': lineTotal,
        'is_removed': isRemoved ? 1 : 0,
        'removed_reason': removedReason,
        'added_by_user_id': addedByUserId,
        'removed_by_user_id': removedByUserId,
        'created_at': createdAt.toIso8601String(),
      };
}
