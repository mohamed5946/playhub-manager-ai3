import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_constants.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../core/widgets/blurred_dialog.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/password_field.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/staggered_list.dart';
import '../../../data/models/audit_entry.dart';
import '../../../data/services/recovery_service.dart';
import '../../../providers.dart';
import '../../auth/auth_controller.dart';
import '../settings_providers.dart';

/// تبويب الأمان والتدقيق — تغيير باسورد الأدمن وعرض سجل التدقيق.
class SecurityTab extends ConsumerStatefulWidget {
  const SecurityTab({super.key});

  @override
  ConsumerState<SecurityTab> createState() => _SecurityTabState();
}

class _SecurityTabState extends ConsumerState<SecurityTab> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _new = TextEditingController();
  final TextEditingController _confirmation = TextEditingController();
  final TextEditingController _mainCode = TextEditingController();

  String? _message;
  String? _recoveryMessage;

  bool _busy = false;
  bool _recoveryBusy = false;
  bool _variableCodeSet = false;
  bool _mainCodeSet = false;

  @override
  void initState() {
    super.initState();
    _loadRecoveryStatus();
  }

  Future<void> _loadRecoveryStatus() async {
    final recovery = ref.read(recoveryServiceProvider);
    final variable = await recovery.hasVariableCode();
    final main = await recovery.hasMainCode();
    if (mounted) {
      setState(() {
        _variableCodeSet = variable;
        _mainCodeSet = main;
      });
    }
  }

  /// تدوير الكود المتغيّر — القديم يموت فورًا، والجديد يُعرض مرة واحدة.
  Future<void> _rotateVariableCode() async {
    setState(() {
      _recoveryBusy = true;
      _recoveryMessage = null;
    });
    try {
      final code = await ref.read(recoveryServiceProvider).rotateVariableCode();
      await _loadRecoveryStatus();
      if (!mounted) {
        return;
      }
      setState(() {
        _recoveryBusy = false;
        _recoveryMessage = 'تم إصدار كود متغيّر جديد — القديم أُلغي';
      });
      await showBlurredDialog<void>(
        context: context,
        builder: (context) => _ShowOnceCodeDialog(code: code),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _recoveryBusy = false;
          _recoveryMessage = 'تعذّر تدوير الكود — حاول مرة أخرى';
        });
      }
    }
  }

  /// تعيين/تغيير الكود الرئيسي — يُحفظ كبصمة فقط، ولا يُعرض أبدًا.
  Future<void> _saveMainCode() async {
    final code = _mainCode.text.trim();
    if (RecoveryService.normalizeCode(code).length <
        RecoveryService.minMainCodeLength) {
      setState(() => _recoveryMessage =
          'الكود الرئيسي يجب ألا يقل عن ${RecoveryService.minMainCodeLength} أحرف أو أرقام');
      return;
    }
    setState(() {
      _recoveryBusy = true;
      _recoveryMessage = null;
    });
    try {
      await ref.read(recoveryServiceProvider).setMainCode(code);
      _mainCode.clear();
      await _loadRecoveryStatus();
      if (mounted) {
        setState(() {
          _recoveryBusy = false;
          _recoveryMessage = 'تم حفظ الكود الرئيسي';
        });
        showToast(context, 'تم حفظ الكود الرئيسي للاستعادة',
            type: AppToastType.success);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _recoveryBusy = false;
          _recoveryMessage = 'تعذّر حفظ الكود الرئيسي';
        });
      }
    }
  }

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirmation.dispose();
    _mainCode.dispose();
    super.dispose();
  }

  Future<void> _changePassword() async {
    if (_new.text != _confirmation.text) {
      setState(() => _message = 'كلمتا المرور الجديدتان غير متطابقتين');
      return;
    }
    if (_new.text.length < AppConstants.minPasswordLength) {
      setState(() => _message =
          'كلمة المرور يجب ألا تقل عن ${AppConstants.minPasswordLength} أحرف');
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });

    final repository = ref.read(userRepositoryProvider);
    final stored = await repository.adminPasswordHash();
    final valid = stored != null &&
        await ref.read(passwordServiceProvider).verify(_current.text, stored);
    if (!valid) {
      if (mounted) {
        setState(() {
          _busy = false;
          _message = 'باسورد الأدمن الحالي غير صحيح';
        });
      }
      await ref.read(auditServiceProvider).record(
            action: 'محاولة تغيير باسورد الأدمن',
            actor:
                ref.read(authControllerProvider).valueOrNull?.user?.username ??
                    '—',
            actorUserId:
                ref.read(authControllerProvider).valueOrNull?.user?.id,
            details: 'الباسورد الحالي غير صحيح',
          );
      return;
    }

    await ref
        .read(authControllerProvider.notifier)
        .resetAdminPassword(_new.text);
    await ref.read(auditServiceProvider).record(
          action: 'تغيير باسورد الأدمن',
          actor: ref.read(authControllerProvider).valueOrNull?.user?.username ??
              '—',
          actorUserId:
              ref.read(authControllerProvider).valueOrNull?.user?.id,
          details: 'تم تغيير باسورد الأدمن',
        );
    _current.clear();
    _new.clear();
    _confirmation.clear();
    if (mounted) {
      setState(() {
        _busy = false;
        _message = 'تم تغيير باسورد الأدمن';
      });
    }
  }

  /// وضع المطور — المالك فقط؛ التبديل نفسه مسجّل في التدقيق.
  Future<void> _toggleDeveloperMode(bool enabled) async {
    final auth = ref.read(authControllerProvider).valueOrNull;
    final user = auth?.user;
    if (user == null || !user.role.canManageSettings) {
      return;
    }
    await ref.read(settingsRepositoryProvider).write(
          'developer_mode',
          enabled ? '1' : '0',
        );
    ref.invalidate(developerModeProvider);
    await ref.read(auditServiceProvider).record(
          action: 'تغيير وضع المطور',
          actor: user.username,
          actorUserId: user.id,
          details: enabled ? 'وضع المطور: تشغيل' : 'وضع المطور: إيقاف',
        );
  }

  @override
  Widget build(BuildContext context) {
    final isOwner = ref
            .watch(authControllerProvider)
            .valueOrNull
            ?.user
            ?.role
            .canManageSettings ??
        false;
    final developerMode =
        ref.watch(developerModeProvider).valueOrNull ?? false;
    final sections = <Widget>[
      GlassCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text(
              'تغيير باسورد الأدمن',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'باسورد الأدمن هو مفتاح الإعدادات فقط — لا يفتح جلسات ولا يبيع.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            PasswordField(controller: _current, label: 'الباسورد الحالي'),
            const SizedBox(height: 14),
            PasswordField(controller: _new, label: 'الباسورد الجديد'),
            const SizedBox(height: 14),
            PasswordField(
              controller: _confirmation,
              label: 'تأكيد الباسورد الجديد',
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                GradientButton(
                  compact: true,
                  onPressed: _busy ? null : _changePassword,
                  isLoading: _busy,
                  icon: Icons.key_outlined,
                  child: const Text('حفظ الباسورد'),
                ),
              ],
            ),
            if (_message != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.accent, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 16),
      const GlassCard(
        padding: EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            Icon(Icons.shield_outlined, size: 18, color: AppColors.accent),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'كلمات المرور مشفّرة بـ Argon2id (اتجاه واحد). الحساب يُقفل تلقائيًا بعد 5 محاولات فاشلة لمدة 15 دقيقة.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                  height: 1.6,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      const SectionHeader(title: 'سجل التدقيق', icon: Icons.history),
      const _AuditPreview(),
      if (isOwner) ...<Widget>[
        const SizedBox(height: 18),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: <Widget>[
              Checkbox(
                value: developerMode,
                onChanged: (value) => _toggleDeveloperMode(value ?? false),
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'وضع المطور',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'يُظهر السجل التشخيصي وسجل التدقيق في صفحة السجلات — الكتابة فيهما مستمرة دائمًا.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const SectionHeader(
          title: 'أكواد استعادة كلمة مرور المالك',
          icon: Icons.vpn_key_outlined,
        ),
        const SizedBox(height: 10),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text(
                'الكود المتغيّر يُستخدم مرة واحدة ثم يموت ويُصدر البرنامج كودًا جديدًا؛ '
                'الكود الرئيسي يبقى صالحًا بعد كل استخدام. لا تُعرض الأكواد الحالية أبدًا — '
                'تُحفظ مشفّرة (Argon2id) فقط.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'الكود المتغيّر: ${_variableCodeSet ? 'مُعيَّن' : 'غير مُعيَّن'}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  GradientButton(
                    compact: true,
                    secondary: true,
                    onPressed: _recoveryBusy ? null : _rotateVariableCode,
                    isLoading: _recoveryBusy,
                    icon: Icons.refresh_outlined,
                    child: const Text('تدوير الكود المتغيّر'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'الكود الرئيسي: ${_mainCodeSet ? 'مُعيَّن' : 'غير مُعيَّن'}',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              PasswordField(
                controller: _mainCode,
                label: 'الكود الرئيسي الجديد',
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  GradientButton(
                    compact: true,
                    onPressed: _recoveryBusy ? null : _saveMainCode,
                    isLoading: _recoveryBusy,
                    icon: Icons.key_outlined,
                    child: const Text('حفظ الكود الرئيسي'),
                  ),
                ],
              ),
              if (_recoveryMessage != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  _recoveryMessage!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    ];

    return AppBackground(
      child: StaggeredListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
        itemCount: sections.length,
        itemBuilder: (context, index) => sections[index],
      ),
    );
  }
}

/// حوار يعرض كودًا مرة واحدة فقط — بعد تدوير الكود المتغيّر.
/// لا يُعرض الكود في أي مكان آخر بعد إغلاق هذا الحوار.
class _ShowOnceCodeDialog extends StatelessWidget {
  const _ShowOnceCodeDialog({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('الكود المتغيّر الجديد'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            'احفظ هذا الكود الآن — لن يُعرض مرة أخرى، والكود القديم أُلغي:',
            style: TextStyle(
              color: AppColors.warning,
              fontSize: 13,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.accent),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: SelectableText(
                    code,
                    key: const Key('rotated-variable-recovery-code'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'نسخ الكود',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: code));
                    if (context.mounted) {
                      showToast(context, 'تم نسخ الكود',
                          type: AppToastType.success);
                    }
                  },
                  icon: const Icon(Icons.copy_outlined, size: 19),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: <Widget>[
        GradientButton(
          compact: true,
          onPressed: () => Navigator.of(context).pop(),
          icon: Icons.check_circle_outline,
          child: const Text('تم، سأحفظ الكود'),
        ),
      ],
    );
  }
}

class _AuditPreview extends ConsumerStatefulWidget {
  const _AuditPreview();

  @override
  ConsumerState<_AuditPreview> createState() => _AuditPreviewState();
}

class _AuditPreviewState extends ConsumerState<_AuditPreview> {
  Future<List<AuditEntry>>? _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(auditRepositoryProvider).recent(limit: 60);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<AuditEntry>>(
      future: _future,
      builder: (context, snapshot) {
        final entries = snapshot.data ?? const <AuditEntry>[];
        if (entries.isEmpty) {
          return const Text(
            'سجل التدقيق فارغ.',
            style: TextStyle(color: AppColors.textDisabled, fontSize: 12.5),
          );
        }
        return Column(
          children: <Widget>[
            for (final entry in entries.take(40))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.circle, size: 7, color: AppColors.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        entry.action,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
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
              ),
          ],
        );
      },
    );
  }
}
