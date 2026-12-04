import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/password_field.dart';
import '../auth/auth_controller.dart';

/// نتيجة طلب الحذف الناعم.
class DeletionRequest {
  const DeletionRequest({required this.reason, required this.adminApproved});

  /// سبب الحذف — إلزامي ولا بد من كتابته.
  final String reason;

  /// هل حصلت موافقة الأدمن؟
  final bool adminApproved;
}

/// حوار الحذف الناعم: سبب إلزامي + موافقة الأدمن عندما يكون المنفّذ موظفًا.
///
/// الصنف المحذوف يختفي من البيع ويبقى في السجل مع السبب ومن حذّله.
class DeletionReasonDialog extends ConsumerStatefulWidget {
  const DeletionReasonDialog({
    super.key,
    required this.title,
    required this.description,
    this.requireAdminApproval = false,
    this.confirmLabel = 'حذف',
  });

  final String title;
  final String description;

  /// الموظف يحتاج باسورد الأدمن للموافقة على الحذف.
  final bool requireAdminApproval;

  final String confirmLabel;

  @override
  ConsumerState<DeletionReasonDialog> createState() =>
      _DeletionReasonDialogState();
}

class _DeletionReasonDialogState extends ConsumerState<DeletionReasonDialog> {
  final TextEditingController _reason = TextEditingController();
  final TextEditingController _password = TextEditingController();

  String? _error;

  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'سبب الحذف مطلوب');
      return;
    }
    if (reason.length < 3) {
      setState(() => _error = 'اكتب سبب الحذف بشكل أوضح');
      return;
    }

    var approved = !widget.requireAdminApproval;
    if (widget.requireAdminApproval) {
      final password = _password.text;
      if (password.isEmpty) {
        setState(() => _error = 'باسورد الأدمن مطلوب للموافقة على الحذف');
        return;
      }
      setState(() {
        _busy = true;
        _error = null;
      });
      approved = await ref
          .read(authControllerProvider.notifier)
          .verifyAdminPassword(password);
      if (!approved) {
        if (!mounted) {
          return;
        }
        setState(() {
          _busy = false;
          _error = 'باسورد الأدمن غير صحيح';
        });
        return;
      }
    }

    if (!mounted) {
      return;
    }
    Navigator.of(context).pop(
      DeletionRequest(reason: reason, adminApproved: approved),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              widget.title,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.description,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            AppTextField(
              controller: _reason,
              label: 'سبب الحذف (إلزامي)',
              hint: 'مثال: الصنف تالف',
              maxLines: 2,
            ),
            if (widget.requireAdminApproval) ...<Widget>[
              const SizedBox(height: 14),
              PasswordField(
                controller: _password,
                label: 'باسورد الأدمن للموافقة',
              ),
              const SizedBox(height: 8),
              const Text(
                'حذف صنف أثناء الشغل يحتاج موافقة الأدمن، ويُسجَّل في سجل التدقيق.',
                style: TextStyle(
                  color: AppColors.textDisabled,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
              ),
              child: _busy
                  ? const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(widget.confirmLabel),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
