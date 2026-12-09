import '../data/settings.dart';

class Role {
  static const admin = 'admin';
  static const manager = 'manager';
  static const cashier = 'cashier';

  static String label(String r) =>
      switch (r) { admin => 'المالك / الأدمن', manager => 'مدير', _ => 'كاشير' };
}

/// صلاحيات حسب الدور (القسم 3). الموظف: تشغيل وبيع فقط.
class Perm {
  static bool isAdmin(String role) => role == Role.admin;
  static bool isManager(String role) => role == Role.admin || role == Role.manager;

  static bool openSettings(String role) => role == Role.admin;
  static bool discount(String role) => isManager(role) || Settings.getB('cashier_can_discount');
  static bool expense(String role) => isManager(role) || Settings.getB('cashier_can_expense');
  static bool refund(String role) => isManager(role);
  static bool viewReports(String role) => isManager(role);
  static bool manageInventory(String role) => isManager(role);
  static bool manageMaintenance(String role) => isManager(role);
  static bool managePackages(String role) => isManager(role);
  static bool manageCustomers(String role) => true;
  static bool manageTournaments(String role) => isManager(role);
  static bool backup(String role) => isManager(role);
  static bool employees(String role) => role == Role.admin;
  static bool viewAudit(String role) => role == Role.admin;
  static bool closeAnyShift(String role) => isManager(role);
}
