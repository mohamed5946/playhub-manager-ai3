import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_constants.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/password_field.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/staggered_list.dart';
import '../../../data/models/audit_entry.dart';
import '../../../providers.dart';
import '../../auth/auth_controller.dart';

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

  String? _message;

  bool _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirmation.dispose();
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

  @override
  Widget build(BuildContext context) {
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
            FilledButton.icon(
              onPressed: _busy ? null : _changePassword,
              icon: const Icon(Icons.key_outlined, size: 19),
              label: const Text('حفظ الباسورد'),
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
