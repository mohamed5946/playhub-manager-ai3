/// نطاق خصم الولاء — على مبلغ اللعب (الأساسي + الوقت الإضافي
/// المحصَّل)، أو على اللعب + الطلبات. الوقت الإضافي المعفى لا يُخصم.
enum LoyaltyDiscountScope {
  play('play', 'مبلغ اللعب فقط'),
  total('total', 'الإجمالي (اللعب + الطلبات)');

  const LoyaltyDiscountScope(this.key, this.label);

  final String key;
  final String label;

  static LoyaltyDiscountScope fromName(String? value) {
    switch (value) {
      case 'total':
        return LoyaltyDiscountScope.total;
      case 'play':
      default:
        return LoyaltyDiscountScope.play;
    }
  }
}

/// إعدادات المحل العامة.
class AppSettings {
  const AppSettings({
    required this.shopName,
    required this.invoicePrefix,
    required this.autoBackupEnabled,
    required this.backupRetentionCount,
    required this.backupFolderPath,
    required this.lastBackupDate,
    this.loyaltyDiscountPercent = 0,
    this.loyaltyDiscountScope = LoyaltyDiscountScope.play,
  });

  final String shopName;
  final String invoicePrefix;
  final bool autoBackupEnabled;
  final int backupRetentionCount;
  final String backupFolderPath;
  final DateTime? lastBackupDate;

  /// نسبة خصم الولاء للعملاء المسجّلين بجوالهم (0–100) — 0 تعني مغلق.
  final int loyaltyDiscountPercent;

  /// نطاق خصم الولاء — اللعب وحده افتراضيًا.
  final LoyaltyDiscountScope loyaltyDiscountScope;

  static const AppSettings defaults = AppSettings(
    shopName: 'PlayHub',
    invoicePrefix: 'INV',
    autoBackupEnabled: true,
    backupRetentionCount: 7,
    backupFolderPath: '',
    lastBackupDate: null,
    loyaltyDiscountPercent: 0,
    loyaltyDiscountScope: LoyaltyDiscountScope.play,
  );

  AppSettings copyWith({
    String? shopName,
    String? invoicePrefix,
    bool? autoBackupEnabled,
    int? backupRetentionCount,
    String? backupFolderPath,
    DateTime? lastBackupDate,
    int? loyaltyDiscountPercent,
    LoyaltyDiscountScope? loyaltyDiscountScope,
  }) =>
      AppSettings(
        shopName: shopName ?? this.shopName,
        invoicePrefix: invoicePrefix ?? this.invoicePrefix,
        autoBackupEnabled: autoBackupEnabled ?? this.autoBackupEnabled,
        backupRetentionCount: backupRetentionCount ?? this.backupRetentionCount,
        backupFolderPath: backupFolderPath ?? this.backupFolderPath,
        lastBackupDate: lastBackupDate ?? this.lastBackupDate,
        loyaltyDiscountPercent:
            loyaltyDiscountPercent ?? this.loyaltyDiscountPercent,
        loyaltyDiscountScope:
            loyaltyDiscountScope ?? this.loyaltyDiscountScope,
      );

  factory AppSettings.fromMap(Map<String, Object?> map) => AppSettings(
        shopName: map['shop_name'] as String? ?? 'PlayHub',
        invoicePrefix: map['invoice_prefix'] as String? ?? 'INV',
        autoBackupEnabled: (map['auto_backup_enabled'] as int? ?? 1) == 1,
        backupRetentionCount: (map['backup_retention_count'] as int? ?? 7),
        backupFolderPath: map['backup_folder_path'] as String? ?? '',
        lastBackupDate: map['last_backup_date'] == null
            ? null
            : DateTime.parse(map['last_backup_date'] as String),
        loyaltyDiscountPercent:
            (map['loyalty_discount_percent'] as int? ?? 0),
        loyaltyDiscountScope:
            LoyaltyDiscountScope.fromName(map['loyalty_discount_scope'] as String?),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'shop_name': shopName,
        'invoice_prefix': invoicePrefix,
        'auto_backup_enabled': autoBackupEnabled ? 1 : 0,
        'backup_retention_count': backupRetentionCount,
        'backup_folder_path': backupFolderPath,
        'last_backup_date': lastBackupDate?.toIso8601String(),
        'loyalty_discount_percent': loyaltyDiscountPercent,
        'loyalty_discount_scope': loyaltyDiscountScope.key,
      };
}
