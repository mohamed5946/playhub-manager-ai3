import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/password_field.dart';
import '../../data/services/recovery_service.dart';
import 'auth_controller.dart';

/// استعادة كلمة مرور المالك من شاشة الدخول — بلا بريد ولا رسائل.
///
/// 3 مراحل: إدخال كود الاستعادة (المتغيّر أو الرئيسي) ← كلمة مرور
/// جديدة إجبارية ← إن كان الكود متغيّرًا يُعرض الكود الجديد مرة واحدة.
/// الكود المتغيّر يُستخدم مرة واحدة ثم يموت؛ الكود الرئيسي يبقى صالحًا.
class PasswordRecoveryDialog extends ConsumerStatefulWidget {
  const PasswordRecoveryDialog({super.key});

  @override
  ConsumerState<PasswordRecoveryDialog> createState() =>
      _PasswordRecoveryDialogState();
}

class _PasswordRecoveryDialogState
    extends ConsumerState<PasswordRecoveryDialog> {
  final TextEditingController _code = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirmation = TextEditingController();

  /// 0: إدخال الكود، 1: كلمة المرور الجديدة، 2: عرض الكود الجديد.
  int _phase = 0;
  RecoveryCodeKind? _kind;
  String? _newVariableCode;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _verifyCode() async {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'اكتب كود الاستعادة');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .verifyRecoveryCode(_code.text);
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    if (!result.success || result.recoveryKind == null) {
      setState(() => _error = result.message ?? 'كود الاستعادة غير صحيح');
      return;
    }
    setState(() {
      _kind = result.recoveryKind;
      _phase = 1;
      _error = null;
    });
  }

  Future<void> _saveNewPassword() async {
    if (_password.text != _confirmation.text) {
      setState(() => _error = 'كلمتا المرور غير متطابقتين');
      return;
    }
    if (_password.text.length < AppConstants.minPasswordLength) {
      setState(() => _error =
          'كلمة المرور يجب ألا تقل عن ${AppConstants.minPasswordLength} أحرف');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result =
        await ref.read(authControllerProvider.notifier).completeRecovery(
              kind: _kind!,
              newPassword: _password.text,
              confirmation: _confirmation.text,
            );
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    if (!result.success) {
      setState(() => _error = result.message ?? 'تعذّرت الاستعادة');
      return;
    }
    if (result.variableCode != null) {
      setState(() {
        _newVariableCode = result.variableCode;
        _phase = 2;
      });
      return;
    }
    showToast(
      context,
      'تم تغيير كلمة مرور المالك — سجّل دخولك بالكلمة الجديدة',
      type: AppToastType.success,
    );
    Navigator.of(context).pop(true);
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      showToast(context, 'تم نسخ الكود', type: AppToastType.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: <Widget>[
          Icon(Icons.key_outlined, color: AppColors.accent, size: 20),
          SizedBox(width: 10),
          Text('استعادة كلمة مرور المالك'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_phase == 0) ...<Widget>[
            const Text(
              'أدخل كود الاستعادة: الكود المتغيّر (يُستخدم مرة واحدة) أو '
              'الكود الرئيسي (يبقى صالحًا بعد كل استخدام). '
              '5 محاولات خاطئة تقفل الاستعادة 15 دقيقة.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _code,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _verifyCode(),
              decoration: const InputDecoration(
                labelText: 'كود الاستعادة',
                hintText: 'XXXX-XXXX-XXXX-XXXX',
                prefixIcon: Icon(Icons.vpn_key_outlined),
              ),
            ),
          ],
          if (_phase == 1) ...<Widget>[
            Text(
              _kind == RecoveryCodeKind.variable
                  ? 'تم التحقق بالكود المتغيّر — اكتب كلمة مرور جديدة للمالك. '
                      'بعد الحفظ سيُعرض كود استعادة جديد مرة واحدة.'
                  : 'تم التحقق بالكود الرئيسي — اكتب كلمة مرور جديدة للمالك. '
                      'الكود الرئيسي يبقى صالحًا.',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 16),
            PasswordField(
              controller: _password,
              label: 'كلمة المرور الجديدة',
              autofocus: true,
            ),
            const SizedBox(height: 14),
            PasswordField(
              controller: _confirmation,
              label: 'تأكيد كلمة المرور الجديدة',
            ),
          ],
          if (_phase == 2) ...<Widget>[
            const Text(
              'تم تغيير كلمة مرور المالك. هذا كود الاستعادة المتغيّر الجديد — '
              'احفظه الآن، لن يُعرض مرة أخرى:',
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
                      _newVariableCode ?? '',
                      key: const Key('new-variable-recovery-code'),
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
                    onPressed: () => _copyCode(_newVariableCode ?? ''),
                    icon: const Icon(Icons.copy_outlined, size: 19),
                  ),
                ],
              ),
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        if (_phase == 2)
          GradientButton(
            compact: true,
            onPressed: () {
              showToast(
                context,
                'تم تغيير كلمة مرور المالك — سجّل دخولك بالكلمة الجديدة',
                type: AppToastType.success,
              );
              Navigator.of(context).pop(true);
            },
            icon: Icons.check_circle_outline,
            child: const Text('تم، سأحفظ الكود'),
          )
        else ...<Widget>[
          TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          GradientButton(
            compact: true,
            onPressed: _busy
                ? null
                : (_phase == 0 ? _verifyCode : _saveNewPassword),
            isLoading: _busy,
            icon: Icons.key_outlined,
            child: Text(_phase == 0 ? 'تحقق من الكود' : 'حفظ كلمة المرور'),
          ),
        ],
      ],
    );
  }
}
