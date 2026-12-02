/// ثوابت تشغيلية موحّدة عبر المشروع.
class AppConstants {
  AppConstants._();

  static const String appName = 'PlayHub Manager';
  static const String appTagline = 'نظام إدارة محلات الألعاب';
  static const String currencyCode = 'EGP';
  static const String currencySymbol = 'ج.م';

  /// عدد الـ Partitions المقترح عند أول إعداد (SRS 5.4).
  static const int defaultPartitionCount = 4;

  /// أقل طول مسموح لكلمة المرور.
  static const int minPasswordLength = 8;

  /// عدد المحاولات الفاشلة قبل قفل الحساب.
  static const int maxFailedAttempts = 5;

  /// مدة قفل الحساب بعد تجاوز المحاولات الفاشلة.
  static const Duration lockoutDuration = Duration(minutes: 15);

  static const String databaseFileName = 'playhub.db';
  static const String backupFolderName = 'backups';
  static const String backupFilePrefix = 'playhub-backup';

  /// الفاصل بين عناصر القوائم في الحركة المتدرجة.
  static const Duration staggerSpacing = Duration(milliseconds: 65);

  /// مدة الحركة المتدرجة لعنصر واحد.
  static const Duration staggerDuration = Duration(milliseconds: 420);

  /// أقصى عدد عناصر يشارك في التأخير حتى لا تتأخر القوائم الطويلة.
  static const int staggerMaxIndex = 14;
}
