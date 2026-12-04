import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';

import '../../../core/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/staggered_list.dart';
import '../../../providers.dart';
import '../../auth/auth_controller.dart';
import '../settings_providers.dart';
import '../../../core/widgets/gradient_button.dart';

/// تبويب النسخ الاحتياطي والاستعادة.
class BackupTab extends ConsumerStatefulWidget {
  const BackupTab({super.key});

  @override
  ConsumerState<BackupTab> createState() => _BackupTabState();
}

class _BackupTabState extends ConsumerState<BackupTab> {
  final TextEditingController _folder = TextEditingController();
  final TextEditingController _retention = TextEditingController();

  bool _loaded = false;

  bool _busy = false;

  bool _autoBackup = true;

  String? _message;

  String? _error;

  @override
  void dispose() {
    _folder.dispose();
    _retention.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final settings =
        await ref.read(settingsRepositoryProvider).loadAppSettings();
    final retention = int.tryParse(_retention.text.trim());
    if (retention == null || retention < 1) {
      if (mounted) {
        setState(() {
          _error = 'عدد النسخ المحتفظ بها غير صالح — أدخل رقمًا 1 أو أكثر';
          _message = null;
        });
      }
      return;
    }
    await ref
        .read(settingsRepositoryProvider)
        .saveAppSettings(settings.copyWith(
          backupFolderPath: _folder.text.trim(),
          backupRetentionCount: retention,
          autoBackupEnabled: _autoBackup,
        ));
    await ref.read(auditServiceProvider).record(
          action: 'تعديل إعدادات النسخ الاحتياطي',
          actor: ref.read(authControllerProvider).valueOrNull?.user?.username ??
              '—',
          actorUserId:
              ref.read(authControllerProvider).valueOrNull?.user?.id,
          entityType: 'backup',
          details:
              'تلقائي يومي: ${_autoBackup ? 'مفعّل' : 'متوقف'} — الاحتفاظ: $retention نسخة',
          beforeJson: <String, Object?>{
            'auto_backup_enabled': settings.autoBackupEnabled,
            'backup_retention_count': settings.backupRetentionCount,
            'backup_folder_path': settings.backupFolderPath,
          },
          afterJson: <String, Object?>{
            'auto_backup_enabled': _autoBackup,
            'backup_retention_count': retention,
            'backup_folder_path': _folder.text.trim(),
          },
        );
    if (mounted) {
      setState(() {
        _message = 'تم حفظ إعدادات النسخ الاحتياطي';
        _error = null;
      });
    }
  }

  Future<void> _browse() async {
    try {
      final path = await getDirectoryPath();
      if (path != null && mounted) {
        setState(() => _folder.text = path);
      }
    } catch (_) {
      if (mounted) {
        setState(
            () => _message = 'تعذّر فتح اختيار المجلد — اكتب المسار يدويًا');
      }
    }
  }

  Future<void> _backupNow() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await ref.read(backupServiceProvider).createBackup(
          actor: ref.read(authControllerProvider).valueOrNull?.user?.username ??
              '—',
        );
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _message = result.message;
    });
  }

  Future<void> _restore() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final file = await openFile();
      if (file == null) {
        if (mounted) {
          setState(() {
            _busy = false;
            _message = 'تم إلغاء الاستعادة';
          });
        }
        return;
      }
      final ok = await ref.read(backupServiceProvider).restoreFrom(
            file.path,
            actor:
                ref.read(authControllerProvider).valueOrNull?.user?.username ??
                    '—',
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _message = ok
            ? 'تمت الاستعادة بنجاح — البيانات الحالية من النسخة المختارة'
            : 'النسخة غير سليمة — لم يتم الاستعادة';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _message = 'تعذّر الاستعادة: $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);

    return AppBackground(
      child: settings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text(error.toString())),
        data: (data) {
          if (!_loaded) {
            _loaded = true;
            _folder.text = data.backupFolderPath;
            _retention.text = data.backupRetentionCount.toString();
            _autoBackup = data.autoBackupEnabled;
          }
          final sections = <Widget>[
            GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    'مكان النسخ الاحتياطية',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'اتركه فارغًا ليُحفظ داخل مجلد البرنامج، أو اختر قرصًا خارجيًا أو ذاكرة USB.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _folder,
                    label: 'مسار المجلد',
                    suffix: IconButton(
                      tooltip: 'اختيار مجلد',
                      onPressed: _browse,
                      icon: const Icon(Icons.folder_open_outlined, size: 19),
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _retention,
                    label: 'عدد النسخ المحتفظ بها',
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 6),
                  CheckboxListTile(
                    value: _autoBackup,
                    onChanged: (value) => setState(
                      () => _autoBackup = value ?? false,
                    ),
                    title: const Text(
                      'نسخة تلقائية يومية',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'نسخة واحدة كل يوم عند فتح البرنامج، والقديم يُحذف تلقائيًا بعد العدد المحدد.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      GradientButton(
                        compact: true,
                        onPressed: _save,
                        icon: Icons.save_outlined,
                        child: const Text('حفظ'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const Icon(Icons.cloud_done_outlined,
                          size: 19, color: AppColors.success),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'آخر نسخة احتياطية',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        data.lastBackupDate == null
                            ? 'لا توجد'
                            : _format(data.lastBackupDate!),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      GradientButton(
                        compact: true,
                        onPressed: _busy ? null : _backupNow,
                        icon: Icons.backup_outlined,
                        child: const Text('نسخة احتياطية الآن'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      GradientButton(
                        compact: true,
                        secondary: true,
                        onPressed: _busy ? null : _restore,
                        icon: Icons.settings_backup_restore,
                        child: const Text('استعادة من ملف نسخة'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'الاستعادة تستبدل البيانات الحالية بالكامل — خذ نسخة قبل أي استعادة.',
                    style: TextStyle(
                      color: AppColors.textDisabled,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (_message != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.accent, fontSize: 12.5),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 18),
            const SectionHeader(title: 'كيف يعمل النسخ الاحتياطي'),
            const _BackupNotes(),
          ];

          return StaggeredListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
            itemCount: sections.length,
            itemBuilder: (context, index) => sections[index],
          );
        },
      ),
    );
  }

  static String _format(DateTime value) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${value.year}/${two(value.month)}/${two(value.day)} ${two(value.hour)}:${two(value.minute)}';
  }
}

class _BackupNotes extends StatelessWidget {
  const _BackupNotes();

  @override
  Widget build(BuildContext context) {
    const List<String> notes = <String>[
      'نسخة يدوية بضغطة، ونسخة تلقائية يومية.',
      'كل نسخة يتم التحقق من سلامتها قبل حفظها.',
      'النسخ تُحفظ في مجلد فرعي باسم إصدار البرنامج (مثال: backups/1.0.4).',
      'النسخ القديمة تتجاوز العدد المحدد تُحذف تلقائيًا.',
      'ملف النسخة هو وسيلة نقل البيانات الوحيدة عند تغيير الجهاز.',
    ];

    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(Icons.check_circle_outline,
                      size: 15, color: AppColors.accent),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      note,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
