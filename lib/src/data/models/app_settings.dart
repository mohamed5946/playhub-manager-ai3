/// إعدادات المحل العامة.
class AppSettings {
  const AppSettings({
    required this.shopName,
    required this.invoicePrefix,
    required this.autoBackupEnabled,
    required this.backupRetentionCount,
    required this.backupFolderPath,
    required this.lastBackupDate,
  });

  final String shopName;
  final String invoicePrefix;
  final bool autoBackupEnabled;
  final int backupRetentionCount;
  final String backupFolderPath;
  final DateTime? lastBackupDate;

  static const AppSettings defaults = AppSettings(
    shopName: 'PlayHub',
    invoicePrefix: 'INV',
    autoBackupEnabled: true,
    backupRetentionCount: 7,
    backupFolderPath: '',
    lastBackupDate: null,
  );

  AppSettings copyWith({
    String? shopName,
    String? invoicePrefix,
    bool? autoBackupEnabled,
    int? backupRetentionCount,
    String? backupFolderPath,
    DateTime? lastBackupDate,
  }) =>
      AppSettings(
        shopName: shopName ?? this.shopName,
        invoicePrefix: invoicePrefix ?? this.invoicePrefix,
        autoBackupEnabled: autoBackupEnabled ?? this.autoBackupEnabled,
        backupRetentionCount: backupRetentionCount ?? this.backupRetentionCount,
        backupFolderPath: backupFolderPath ?? this.backupFolderPath,
        lastBackupDate: lastBackupDate ?? this.lastBackupDate,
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
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'shop_name': shopName,
        'invoice_prefix': invoicePrefix,
        'auto_backup_enabled': autoBackupEnabled ? 1 : 0,
        'backup_retention_count': backupRetentionCount,
        'backup_folder_path': backupFolderPath,
        'last_backup_date': lastBackupDate?.toIso8601String(),
      };
}
