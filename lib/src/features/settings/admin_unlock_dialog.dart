import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/widgets/password_field.dart';
import '../auth/auth_controller.dart';

/// طلب باسورد الأدمن قبل فتح الإعدادات.
class AdminUnlockDialog extends ConsumerStatefulWidget {
  const AdminUnlockDialog({super.key});

  @override
  ConsumerState<AdminUnlockDialog> createState() => _AdminUnlockDialogState();
}

class _AdminUnlockDialogState extends ConsumerState<AdminUnlockDialog> {
  final TextEditingController _password = TextEditingController();

  String? _error;

  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .unlockSettings(_password.text);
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
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Row(
              children: <Widget>[
                Icon(Icons.lock_outline, color: AppColors.accent, size: 20),
                SizedBox(width: 10),
                Text(
                  'فتح الإعدادات',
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
              'الإعدادات محمية بباسورد الأدمن. الموظف لا يصل إليها بأي طريقة.',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 18),
            PasswordField(
              controller: _password,
              label: 'باسورد الأدمن',
              autofocus: true,
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 19,
                      height: 19,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('فتح'),
            ),
          ],
        ),
      ),
    );
  }
}
