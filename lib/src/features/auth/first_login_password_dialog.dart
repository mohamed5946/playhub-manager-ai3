import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/password_field.dart';
import 'auth_controller.dart';

/// نافذة تغيير كلمة المرور عند أول دخول — صغيرة بحجم نافذة الفاتورة،
/// فوق البرنامج العادي، ولا تُغلق قبل حفظ كلمة مرور صالحة.
class FirstLoginPasswordDialog extends ConsumerStatefulWidget {
  const FirstLoginPasswordDialog({super.key});

  @override
  ConsumerState<FirstLoginPasswordDialog> createState() =>
      _FirstLoginPasswordDialogState();
}

class _FirstLoginPasswordDialogState
    extends ConsumerState<FirstLoginPasswordDialog> {
  late final TextEditingController _name;
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirmation = TextEditingController();

  String? _error;

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).valueOrNull?.user;
    _name = TextEditingController(
      text: user == null
          ? ''
          : (user.displayName.isEmpty ? user.username : user.displayName),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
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
    final result = await ref
        .read(authControllerProvider.notifier)
        .changeFirstLoginPassword(
          _password.text,
          _confirmation.text,
          displayName: _name.text,
        );
    if (!mounted) {
      return;
    }
    if (result.success) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = result.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Icon(Icons.key_outlined,
                        color: AppColors.accent, size: 20),
                    SizedBox(width: 10),
                    Text(
                      'غيّر كلمة المرور',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'هذه أول مرة تسجل فيها الدخول بهذا الحساب. اكتب اسمك وكلمة مرور جديدة للمتابعة.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),
                AppTextField(
                  controller: _name,
                  label: 'الاسم',
                ),
                const SizedBox(height: 14),
                PasswordField(
                  controller: _password,
                  label: 'كلمة المرور الجديدة',
                  autofocus: true,
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 14),
                PasswordField(
                  controller: _confirmation,
                  label: 'تأكيد كلمة المرور',
                  onSubmitted: (_) => _submit(),
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style:
                        const TextStyle(color: AppColors.danger, fontSize: 13),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    GradientButton(
                      compact: true,
                      onPressed: _busy ? null : _submit,
                      isLoading: _busy,
                      child: const Text('حفظ والدخول'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
