import 'product_category.dart';

/// صنف في المنيو يعرّفه الأدمن وحده. الأسعار بالأقروش.
class Product {
  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.salePrice,
    required this.isActive,
    required this.isRemoved,
    required this.createdAt,
    this.purchasePrice,
    this.removedReason,
    this.removedAt,
    this.removedBy,
    this.updatedAt,
  });

  final int id;
  final String name;
  final ProductCategory category;

  /// سعر البيع بالأقروش.
  final int salePrice;

  /// سعر الشراء بالأقروش — لحساب هامش الربح.
  final int? purchasePrice;

  final bool isActive;

  /// حذف ناعم: الصنف يختفي من البيع ويبقى في السجل مع سبب الحذف.
  final bool isRemoved;

  final String? removedReason;
  final DateTime? removedAt;
  final String? removedBy;

  final DateTime createdAt;
  final DateTime? updatedAt;

  factory Product.fromMap(Map<String, Object?> map) => Product(
        id: map['id'] as int,
        name: map['name'] as String,
        category: ProductCategory.fromName(map['category'] as String),
        salePrice: map['sale_price'] as int,
        purchasePrice: map['purchase_price'] as int?,
        isActive: (map['is_active'] as int? ?? 1) == 1,
        isRemoved: (map['is_removed'] as int? ?? 0) == 1,
        removedReason: map['removed_reason'] as String?,
        removedAt: map['removed_at'] == null
            ? null
            : DateTime.parse(map['removed_at'] as String),
        removedBy: map['removed_by'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
        updatedAt: map['updated_at'] == null
            ? null
            : DateTime.parse(map['updated_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'name': name,
        'category': category.name,
        'sale_price': salePrice,
        'purchase_price': purchasePrice,
        'is_active': isActive ? 1 : 0,
        'is_removed': isRemoved ? 1 : 0,
        'removed_reason': removedReason,
        'removed_at': removedAt?.toIso8601String(),
        'removed_by': removedBy,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt?.toIso8601String(),
      };
}
