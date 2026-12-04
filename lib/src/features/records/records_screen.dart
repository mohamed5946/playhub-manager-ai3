import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/staggered_list.dart';
import '../../data/models/audit_entry.dart';
import '../../data/models/diagnostics_entry.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import '../settings/settings_providers.dart';
import 'employee_activity_tab.dart';

/// سجل التدقيق والسجل التشخيصي داخل البرنامج + مراجعة نشاط الموظفين.
/// السجلان يظهران فقط في وضع المطور؛ بدونه لا يظهر إلا نشاط الموظفين.
class RecordsScreen extends ConsumerWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOwner = ref
            .watch(authControllerProvider)
            .valueOrNull
            ?.user
            ?.role
            .canManageSettings ??
        false;
    final developerMode = ref.watch(developerModeProvider).valueOrNull ?? false;

    if (!developerMode) {
      return const AppBackground(
        child: Column(
          children: <Widget>[
            Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: <Widget>[
                  Icon(Icons.receipt_long_outlined,
                      size: 19, color: AppColors.accent),
                  SizedBox(width: 10),
                  Text(
                    'السجلات',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: EmployeeActivityTab()),
          ],
        ),
      );
    }

    // وضع المطور مفتوح — المالك: 3 تبويبات (تشخيصي، تدقيق خام، نشاط).
    // المدير والكاشير: تبويبان (تشخيصي، نشاط — الكاشير لنفسه فقط، D1).
    final tabCount = isOwner ? 3 : 2;

    return DefaultTabController(
      length: tabCount,
      child: AppBackground(
        child: Column(
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Row(
                children: <Widget>[
                  Icon(Icons.receipt_long_outlined,
                      size: 19, color: AppColors.accent),
                  SizedBox(width: 10),
                  Text(
                    'السجلات',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            TabBar(
              tabs: <Widget>[
                const Tab(text: 'السجل التشخيصي'),
                if (isOwner) const Tab(text: 'سجل التدقيق'),
                const Tab(text: 'نشاط الموظفين'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  const _DiagnosticsList(),
                  if (isOwner) const _AuditList(),
                  const EmployeeActivityTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiagnosticsList extends ConsumerStatefulWidget {
  const _DiagnosticsList();

  @override
  ConsumerState<_DiagnosticsList> createState() => _DiagnosticsListState();
}

class _DiagnosticsListState extends ConsumerState<_DiagnosticsList> {
  Future<List<DiagnosticsEntry>>? _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(diagnosticsServiceProvider).recent();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<DiagnosticsEntry>>(
      future: _future,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <DiagnosticsEntry>[];
        if (entries.isEmpty) {
          return const EmptyState(
            icon: Icons.check_circle_outline,
            title: 'لا توجد ملاحظات',
            message: 'السجل التشخيصي فارغ — كل شيء يعمل بلا أخطاء مسجّلة.',
          );
        }
        return StaggeredListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: GlassCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                borderColor: _colorOf(entry.level),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(
                          _iconOf(entry.level),
                          size: 17,
                          color: _colorOf(entry.level),
                        ),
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
                    if (entry.details != null &&
                        entry.details!.isNotEmpty) ...<Widget>[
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
              ),
            );
          },
        );
      },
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

class _AuditList extends ConsumerStatefulWidget {
  const _AuditList();

  @override
  ConsumerState<_AuditList> createState() => _AuditListState();
}

class _AuditListState extends ConsumerState<_AuditList> {
  Future<List<AuditEntry>>? _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(auditRepositoryProvider).recent();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<AuditEntry>>(
      future: _future,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <AuditEntry>[];
        if (entries.isEmpty) {
          return const EmptyState(
            icon: Icons.history,
            title: 'سجل التدقيق فارغ',
            message: 'كل عملية إدارية أو حساسة تُسجّل هنا بفاعلها ووقتها.',
          );
        }
        return StaggeredListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: GlassCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.shield_outlined,
                          size: 16,
                          color: AppColors.accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.action,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text(
                          entry.actor,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    if (entry.details != null &&
                        entry.details!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 5),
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
              ),
            );
          },
        );
      },
    );
  }
}
