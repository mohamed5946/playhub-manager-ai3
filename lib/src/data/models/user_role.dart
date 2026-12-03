/// أدوار المستخدمين داخل النظام.
enum UserRole {
  owner('المالك / الأدمن'),
  manager('المدير'),
  cashier('الكاشير / الموظف');

  const UserRole(this.label);

  final String label;

  static UserRole fromName(String value) => UserRole.values.firstWhere(
        (role) => role.name == value,
        orElse: () => UserRole.cashier,
      );

  /// صلاحيات تعديل الأسعار وإضافة المنتجات والأجهزة — للأدمن وحده.
  bool get canManageSettings => this == UserRole.owner;

  /// مراجعة نشاط الموظفين — المالك والمدير فقط (D1).
  bool get canReviewActivity =>
      this == UserRole.owner || this == UserRole.manager;

  /// منح خصم في الدفع — المالك والمدير فقط (W-04).
  bool get canDiscount => this == UserRole.owner || this == UserRole.manager;
}
