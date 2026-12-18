import '../data/settings.dart';

class Role {
  static const admin = 'admin';
  static const manager = 'manager';
  static const cashier = 'cashier';

  static String label(String r) => switch (r) {
        admin => 'المالك / الأدمن',
        manager => 'مدير',
        _ => 'كاشير'
      };
}

/// صلاحيات حسب الدور (القسم 3). الموظف: تشغيل وبيع فقط.
class Perm {
  static bool isAdmin(String role) => role == Role.admin;
  static bool isManager(String role) =>
      role == Role.admin || role == Role.manager;

  static bool openSettings(String role) => role == Role.admin;
  static bool discount(String role) =>
      isManager(role) || Settings.getB('cashier_can_discount');
  static bool expense(String role) =>
      isManager(role) || Settings.getB('cashier_can_expense');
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

/// صفحات البرنامج القابلة للمنح لكل موظف (v1.3.7 — نظام الموظفين).
/// الأدمن يفعّل لكل موظف الصفحات المسموحة بـcheckbox، والموظف
/// يشوف المسموح بس في القائمة والتنقل. الإعدادات والموظفون
/// وقاعدة البيانات للأدمن دائمًا ولا تُمنح.
const kPagePerms = <(String, String)>[
  ('dashboard', 'لوحة التحكم'),
  ('stations', 'الأجهزة'),
  ('invoices', 'الفواتير'),
  ('cashbox', 'الخزنة'),
  ('shifts', 'الورديات'),
  ('reports', 'التقارير'),
  ('insights', 'تحليلات الأعمال'),
  ('customers', 'العملاء'),
  ('packages', 'الباقات والرصيد'),
  ('loyalty', 'الولاء والمكافآت'),
  ('tournaments', 'البطولات'),
  ('inventory', 'المنتجات والمخزون'),
  ('maintenance', 'الصيانة'),
  ('backup', 'النسخ الاحتياطي'),
  ('display', 'شاشة العميل'),
  ('updates', 'التحديثات'),
  ('about', 'عن التطبيق'),
];

/// صفحات لا تُمنح لغير الأدمن أبدًا مهما كانت الصلاحيات المحفوظة.
const kAdminOnlyPages = {'settings', 'employees', 'database'};

/// قوالب صلاحيات جاهزة يبدأ منها الأدمن ثم يعدّل يدويًا.
const kPermTemplates = <String, List<String>>{
  'كاشير': [
    'dashboard',
    'stations',
    'invoices',
    'cashbox',
    'shifts',
    'customers',
    'packages',
    'loyalty',
    'display',
    'updates',
    'about',
  ],
  'مدير وردية': [
    'dashboard',
    'stations',
    'invoices',
    'cashbox',
    'shifts',
    'reports',
    'customers',
    'packages',
    'loyalty',
    'tournaments',
    'inventory',
    'maintenance',
    'display',
    'updates',
    'about',
  ],
  'مشرف': [
    'dashboard',
    'stations',
    'invoices',
    'cashbox',
    'shifts',
    'reports',
    'insights',
    'customers',
    'packages',
    'loyalty',
    'tournaments',
    'inventory',
    'maintenance',
    'backup',
    'display',
    'updates',
    'about',
  ],
};

/// هل يحق لهذا الحساب فتح الصفحة؟ الأدمن كل شيء. الموظف بلا
/// صلاحيات محفوظة (null) يكمل بصلاحيات دوره القديمة حتى يضبطها
/// الأدمن؛ وبصلاحيات محفوظة يشوف المفعّل له فقط.
bool canViewPage(String role, List<String>? pagePerms, String pageId,
    bool Function(String role) roleVisible) {
  if (role == Role.admin) return true;
  if (kAdminOnlyPages.contains(pageId)) return false;
  if (pagePerms == null) return roleVisible(role);
  return pagePerms.contains(pageId);
}
