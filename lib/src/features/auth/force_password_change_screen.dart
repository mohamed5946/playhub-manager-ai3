import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/password_field.dart';
import '../../core/widgets/staggered_entrance.dart';
import 'auth_controller.dart';

/// تغيير كلمة المرور الإجباري عند أول دخول — لا يمكن تخطيه.
class ForcePasswordChangeScreen extends ConsumerStatefulWidget {
  const ForcePasswordChangeScreen({super.key});

  @override
  ConsumerState<ForcePasswordChangeScreen> createState() =>
      _ForcePasswordChangeScreenState();
}

class _ForcePasswordChangeScreenState
    extends ConsumerState<ForcePasswordChangeScreen> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirmation = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  String? _error;

  bool _submitting = false;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .changePassword(_password.text, _confirmation.text);
    if (!mounted) {
      return;
    }
    setState(() => _submitting = false);
    if (!result.success) {
      setState(() => _error = result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const StaggeredEntrance(
                        index: 0,
                        child: Column(
                          children: <Widget>[
                            AppLogo(size: 62),
                            SizedBox(height: 16),
                            Text(
                              'غيّر كلمة المرور',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'هذه أول مرة تسجل فيها الدخول بهذا الحساب. اكتب كلمة مرور جديدة مرتين للمتابعة.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13.5,
                                height: 1.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      StaggeredEntrance(
                        index: 1,
                        child: GlassCard(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              PasswordField(
                                controller: _password,
                                label: 'كلمة المرور الجديدة',
                                autofocus: true,
                                validator: (value) {
                                  if (value == null || value.isEmpty) {
                                    return 'كلمة المرور مطلوبة';
                                  }
                                  if (value.length <
                                      AppConstants.minPasswordLength) {
                                    return 'يجب ألا تقل عن ${AppConstants.minPasswordLength} أحرف';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                              PasswordField(
                                controller: _confirmation,
                                label: 'تأكيد كلمة المرور',
                                validator: (value) => value != _password.text
                                    ? 'كلمتا المرور غير متطابقتين'
                                    : null,
                                onSubmitted: (_) => _submit(),
                              ),
                              if (_error != null) ...<Widget>[
                                const SizedBox(height: 14),
                                Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: AppColors.danger,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 20),
                              FilledButton(
                                onPressed: _submitting ? null : _submit,
                                child: _submitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                        ),
                                      )
                                    : const Text('حفظ والدخول'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
