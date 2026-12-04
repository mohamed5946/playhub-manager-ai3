import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_list.dart';
import '../../data/db/app_database.dart';
import '../../data/db/migrations.dart';
import '../../data/models/diagnostics_entry.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';

/// شاشة أدوات المطور — تُفتح بكود الدعوة فقط، للجلسة الحالية.
///
/// تعرض ما هو موجود أصلًا: السجل التشخيصي + تشخيص البرنامج (الإصدار،
/// مسار قاعدة البيانات وحجمها، إصدار المخطط، ملخص الإعدادات، ومعلومات
/// التخزين). لا قياسات جديدة ولا إرسال لأي بيانات خارج الجهاز.
/// صفحة «حول البرنامج» تبقى مفتوحة لكل الموظفين بلا كود — المقفل
/// هنا أدوات المطور والتشخيص فقط.
class DevToolsScreen extends ConsumerStatefulWidget {
  const DevToolsScreen({super.key});

  @override
  ConsumerState<DevToolsScreen> createState() => _DevToolsScreenState();
}

class _DevToolsScreenState extends ConsumerState<DevToolsScreen> {
  Future<List<DiagnosticsEntry>>? _diagnosticsFuture;
  Future<_AppDiagnostics>? _appFuture;

  @override
  void initState() {
    super.initState();
    _diagnosticsFuture = ref.read(diagnosticsServiceProvider).recent();
    _appFuture = _loadAppDiagnostics();
  }

  Future<_AppDiagnostics> _loadAppDiagnostics() async {
    final database = ref.read(appDatabaseProvider);
    final settings = ref.read(settingsRepositoryProvider);
    final appSettings = await settings.loadAppSettings();
    final developerMode =
        (await settings.read('developer_mode')) == '1';
    final recovery = ref.read(recoveryServiceProvider);
    final dbSize = _databaseSize(database.filePath);
    final diagnosticsCount = await _count(database, 'diagnostics_log');
    final auditCount = await _count(database, 'audit_log');
    return _AppDiagnostics(
      dbPath: database.filePath,
      dbSizeBytes: dbSize,
      schemaVersion: currentSchemaVersion,
      shopName: appSettings.shopName,
      developerMode: developerMode,
      autoBackupEnabled: appSettings.autoBackupEnabled,
      backupRetentionCount: appSettings.backupRetentionCount,
      hasVariableCode: await recovery.hasVariableCode(),
      hasMainCode: await recovery.hasMainCode(),
      diagnosticsCount: diagnosticsCount,
      auditCount: auditCount,
    );
  }

  static int? _databaseSize(String path) {
    if (path == ':memory:') {
      return null;
    }
    try {
      final file = File(path);
      return file.existsSync() ? file.lengthSync() : null;
    } catch (_) {
      return null;
    }
  }

  Future<int> _count(AppDatabase database, String table) async {
    try {
      final rows = await database.database
          .rawQuery('SELECT COUNT(*) AS c FROM $table');
      return (rows.first['c'] as int?) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _diagnosticsFuture = ref.read(diagnosticsServiceProvider).recent();
      _appFuture = _loadAppDiagnostics();
    });
  }

  @override
  Widget build(BuildContext context) {
    final unlocked = ref
            .watch(authControllerProvider)
            .valueOrNull
            ?.devToolsUnlocked ??
        false;
    if (!unlocked) {
      return const AppBackground(
        child: Center(
          child: EmptyState(
            icon: Icons.lock_outline,
            title: 'أدوات المطور مقفلة',
            message:
                'أدخل كود الدعوة من القايمة الجانبية لفتح أدوات المطور.',
          ),
        ),
      );
    }
    return AppBackground(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Row(
              children: <Widget>[
                Icon(Icons.build_outlined,
                    size: 19, color: AppColors.accent),
                SizedBox(width: 10),
                Text(
                  'أدوات المطور',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Spacer(),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<_AppDiagnostics>(
              future: _appFuture,
              builder: (context, appSnapshot) {
                final app = appSnapshot.data;
                return FutureBuilder<List<DiagnosticsEntry>>(
                  future: _diagnosticsFuture,
                  builder: (context, snapshot) {
                    final entries =
                        snapshot.data ?? const <DiagnosticsEntry>[];
                    final sections = <Widget>[
                      if (app != null) ...<Widget>[
                        const SectionHeader(
                          title: 'تشخيص البرنامج',
                          icon: Icons.info_outline,
                        ),
                        const SizedBox(height: 10),
                        _DiagnosticsCard(app: app),
                        const SizedBox(height: 18),
                      ],
                      Row(
                        children: <Widget>[
                          const Expanded(
                            child: SectionHeader(
                              title: 'السجل التشخيصي',
                              icon: Icons.bug_report_outlined,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _refresh,
                            icon: const Icon(Icons.refresh, size: 17),
                            label: const Text('تحديث'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (entries.isEmpty)
                        const EmptyState(
                          icon: Icons.check_circle_outline,
                          title: 'لا توجد ملاحظات',
                          message:
                              'السجل التشخيصي فارغ — كل شيء يعمل بلا أخطاء مسجّلة.',
                        )
                      else
                        for (final entry in entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: _DiagnosticsRow(entry: entry),
                          ),
                    ];
                    return StaggeredListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
                      itemCount: sections.length,
                      itemBuilder: (context, index) => sections[index],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AppDiagnostics {
  const _AppDiagnostics({
    required this.dbPath,
    required this.dbSizeBytes,
    required this.schemaVersion,
    required this.shopName,
    required this.developerMode,
    required this.autoBackupEnabled,
    required this.backupRetentionCount,
    required this.hasVariableCode,
    required this.hasMainCode,
    required this.diagnosticsCount,
    required this.auditCount,
  });

  final String dbPath;
  final int? dbSizeBytes;
  final int schemaVersion;
  final String shopName;
  final bool developerMode;
  final bool autoBackupEnabled;
  final int backupRetentionCount;
  final bool hasVariableCode;
  final bool hasMainCode;
  final int diagnosticsCount;
  final int auditCount;
}

class _DiagnosticsCard extends StatelessWidget {
  const _DiagnosticsCard({required this.app});

  final _AppDiagnostics app;

  @override
  Widget build(BuildContext context) {
    String sizeText() {
      final bytes = app.dbSizeBytes;
      if (bytes == null) {
        return 'قاعدة في الذاكرة';
      }
      if (bytes < 1024) {
        return '$bytes بايت';
      }
      if (bytes < 1024 * 1024) {
        return '${(bytes / 1024).toStringAsFixed(1)} KB';
      }
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _row('إصدار البرنامج', AppConstants.appVersion),
          _row('إصدار مخطط قاعدة البيانات', '${app.schemaVersion}'),
          _row('مسار قاعدة البيانات', app.dbPath),
          _row('حجم قاعدة البيانات', sizeText()),
          _row('اسم المحل', app.shopName),
          _row('وضع المطور', app.developerMode ? 'مفعّل' : 'متوقف'),
          _row('النسخ الاحتياطي التلقائي',
              app.autoBackupEnabled ? 'مفعّل' : 'متوقف'),
          _row('الاحتفاظ بالنسخ', '${app.backupRetentionCount}'),
          _row('كود الاستعادة المتغيّر',
              app.hasVariableCode ? 'مُعيَّن' : 'غير مُعيَّن'),
          _row('الكود الرئيسي للاستعادة',
              app.hasMainCode ? 'مُعيَّن' : 'غير مُعيَّن'),
          _row('مدخلات السجل التشخيصي', '${app.diagnosticsCount}'),
          _row('مدخلات سجل التدقيق', '${app.auditCount}'),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 180,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagnosticsRow extends StatelessWidget {
  const _DiagnosticsRow({required this.entry});

  final DiagnosticsEntry entry;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderColor: _colorOf(entry.level),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(_iconOf(entry.level), size: 17, color: _colorOf(entry.level)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.message,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                entry.category,
                style: const TextStyle(
                  color: AppColors.textDisabled,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          if (entry.details != null && entry.details!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              entry.details!,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Color _colorOf(DiagnosticsLevel level) {
    switch (level) {
      case DiagnosticsLevel.error:
        return AppColors.danger;
      case DiagnosticsLevel.warning:
        return AppColors.warning;
      case DiagnosticsLevel.info:
        return AppColors.accent;
    }
  }

  static IconData _iconOf(DiagnosticsLevel level) {
    switch (level) {
      case DiagnosticsLevel.error:
        return Icons.error_outline;
      case DiagnosticsLevel.warning:
        return Icons.warning_amber_outlined;
      case DiagnosticsLevel.info:
        return Icons.info_outline;
    }
  }
}
