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
}
