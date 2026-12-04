import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/password_field.dart';
import '../auth/auth_controller.dart';

/// بوابة أدوات المطور — حوار مموّه يطلب كود الدعوة.
///
/// كود خاطئ: تنبيه خطأ + تدقيق. المحاولة الخامسة الخاطئة تقفل
/// البوابة 15 دقيقة. النجاح يفتح الأدوات للجلسة فقط.
class DevInviteGateDialog extends ConsumerStatefulWidget {
  const DevInviteGateDialog({super.key});

  @override
  ConsumerState<DevInviteGateDialog> createState() =>
      _DevInviteGateDialogState();
}

class _DevInviteGateDialogState extends ConsumerState<DevInviteGateDialog> {
  final TextEditingController _code = TextEditingController();

  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'اكتب كود الدعوة');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .verifyDevInvite(_code.text);
    if (!mounted) {
      return;
    }
    if (result.success) {
      showToast(context, 'تم فتح أدوات المطور', type: AppToastType.success);
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = result.message ?? 'كود الدعوة غير صحيح';
    });
    showToast(context, _error!, type: AppToastType.error);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: <Widget>[
          Icon(Icons.build_outlined, color: AppColors.accent, size: 20),
          SizedBox(width: 10),
          Text('أدوات المطور'),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const Text(
            'أدوات المطور (السجل التشخيصي وتشخيص البرنامج) مقفلة بكود دعوة. '
            '5 محاولات خاطئة تقفل البوابة 15 دقيقة.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 16),
          PasswordField(
            controller: _code,
            label: 'كود الدعوة',
            autofocus: true,
            onSubmitted: (_) => _submit(),
          ),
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
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        GradientButton(
          compact: true,
          onPressed: _busy ? null : _submit,
          isLoading: _busy,
          icon: Icons.lock_open_outlined,
          child: const Text('فتح'),
        ),
      ],
    );
  }
}
