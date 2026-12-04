/// عميل في برنامج الولاء — يُعرَّف بجواله، وكل المبالغ بالأقروش.
class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.mobile,
    required this.visits,
    required this.totalDiscountPiasters,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final String mobile;

  /// عدد الجلسات التي بدأها العميل بهذا الجوال.
  final int visits;

  /// إجمالي خصومات الولاء التي حصل عليها بالأقروش.
  final int totalDiscountPiasters;

  final DateTime createdAt;
  final DateTime updatedAt;

  factory Customer.fromMap(Map<String, Object?> map) => Customer(
        id: map['id'] as int,
        name: map['name'] as String? ?? '',
        mobile: map['mobile'] as String,
        visits: (map['visits'] as int? ?? 0),
        totalDiscountPiasters: (map['total_discount_piasters'] as int? ?? 0),
        createdAt: DateTime.parse(map['created_at'] as String),
        updatedAt: DateTime.parse(map['updated_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'name': name,
        'mobile': mobile,
        'visits': visits,
        'total_discount_piasters': totalDiscountPiasters,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };
}
