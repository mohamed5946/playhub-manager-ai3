import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/password_field.dart';
import '../../data/models/user.dart';
import '../../data/models/user_role.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import '../../core/widgets/gradient_button.dart';

/// إنشاء حساب موظف أو إعادة تعيين كلمة مروره.
class EmployeeEditorDialog extends ConsumerStatefulWidget {
  const EmployeeEditorDialog({super.key, this.existing});

  final User? existing;

  @override
  ConsumerState<EmployeeEditorDialog> createState() =>
      _EmployeeEditorDialogState();
}

class _EmployeeEditorDialogState extends ConsumerState<EmployeeEditorDialog> {
  late final TextEditingController _username =
      TextEditingController(text: widget.existing?.username ?? '');
  late final TextEditingController _displayName =
      TextEditingController(text: widget.existing?.displayName ?? '');
  final TextEditingController _password = TextEditingController();
  final TextEditingController _pin = TextEditingController();

  late UserRole _role = widget.existing?.role ?? UserRole.cashier;

  bool _resetPassword = false;
  bool _clearPin = false;

  /// معرّف الحساب المنشأ حديثًا — لتثبيت الـ PIN عليه بعد الإنشاء.
  int? _lastCreatedId;

  String? _error;

  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    _password.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final isNew = widget.existing == null;
    if (isNew && _username.text.trim().isEmpty) {
      setState(() => _error = 'اسم المستخدم مطلوب');
      return;
    }
    if (_resetPassword &&
        _password.text.length < AppConstants.minPasswordLength) {
      setState(() => _error =
          'كلمة المرور يجب ألا تقل عن ${AppConstants.minPasswordLength} أحرف');
      return;
    }
    final pinText = _pin.text.trim();
    if (pinText.isNotEmpty &&
        (pinText.length < AppConstants.minPinLength ||
            pinText.length > AppConstants.maxPinLength ||
            int.tryParse(pinText) == null)) {
      setState(() => _error =
          'رقم الموظف (PIN) يجب أن يكون من ${AppConstants.minPinLength} إلى ${AppConstants.maxPinLength} أرقام');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    final repository = ref.read(userRepositoryProvider);
    final audit = ref.read(auditServiceProvider);
    final passwordService = ref.read(passwordServiceProvider);
    final actor =
        ref.read(authControllerProvider).valueOrNull?.user?.username ?? '—';
    final actorId =
        ref.read(authControllerProvider).valueOrNull?.user?.id;

    if (isNew) {
      final hash = await passwordService.hash(_password.text);
      final id = await repository.createUser(
        username: _username.text.trim(),
        displayName: _displayName.text.trim().isEmpty
            ? _username.text.trim()
            : _displayName.text.trim(),
        role: _role,
        passwordHash: hash,
        mustChangePassword: true,
      );
      _lastCreatedId = id;
      await audit.record(
        action: 'إنشاء حساب موظف',
        actor: actor,
        actorUserId: actorId,
        entityType: 'user',
        entityId: id,
        details: '${_username.text.trim()} — ${_role.label} — باسورد افتراضي',
        afterJson: <String, Object?>{
          'username': _username.text.trim(),
          'role': _role.name,
          'display_name': _displayName.text.trim(),
        },
      );
    } else {
      await repository.updateUser(
        widget.existing!.id,
        displayName: _displayName.text.trim().isEmpty
            ? widget.existing!.username
            : _displayName.text.trim(),
        role: _role,
      );
      await audit.record(
        action: 'تعديل حساب موظف',
        actor: actor,
        actorUserId: actorId,
        entityType: 'user',
        entityId: widget.existing!.id,
        details: '${_username.text.trim()} — ${_role.label}',
        beforeJson: <String, Object?>{
          'display_name': widget.existing!.displayName,
          'role': widget.existing!.role.name,
        },
        afterJson: <String, Object?>{
          'display_name': _displayName.text.trim().isEmpty
              ? widget.existing!.username
              : _displayName.text.trim(),
          'role': _role.name,
        },
      );
      if (_resetPassword) {
        final hash = await passwordService.hash(_password.text);
        await repository.setPasswordHash(
          widget.existing!.id,
          hash,
          mustChangePassword: true,
        );
        await audit.record(
          action: 'إعادة تعيين كلمة مرور موظف',
          actor: actor,
          actorUserId: actorId,
          entityType: 'user',
          entityId: widget.existing!.id,
          details: 'تم إجبار تغيير كلمة المرور عند الدخول التالي',
          afterJson: const <String, Object?>{'must_change_password': true},
        );
      }
    }

    // رقم الموظف (PIN) — يُعيَّن أو يُمسح من هنا فقط (الأدمن).
    final targetId = isNew
        ? _lastCreatedId
        : widget.existing!.id;
    if (targetId != null) {
      if (_clearPin) {
        await repository.clearPinHash(targetId);
        await audit.record(
          action: 'إلغاء رقم موظف (PIN)',
          actor: actor,
          actorUserId: actorId,
          entityType: 'user',
          entityId: targetId,
          details: _username.text.trim(),
          afterJson: const <String, Object?>{'pin_set': false},
        );
      } else if (pinText.isNotEmpty) {
        final pinHash = await passwordService.hash(pinText);
        await repository.setPinHash(targetId, pinHash);
        await audit.record(
          action: 'تعيين رقم موظف (PIN)',
          actor: actor,
          actorUserId: actorId,
          entityType: 'user',
          entityId: targetId,
          details: _username.text.trim(),
          afterJson: const <String, Object?>{'pin_set': true},
        );
      }
    }

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.existing == null;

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
              isNew ? 'إنشاء حساب موظف' : 'تعديل ${widget.existing!.username}',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'الموظف يدخل باسم المستخدم وباسورد افتراضي يغيّره عند أول دخول.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 18),
            AppTextField(
              controller: _username,
              label: 'اسم المستخدم',
              hint: 'مثال: محمد',
              icon: Icons.person_outline,
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _displayName,
              label: 'الاسم الظاهر (اختياري)',
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<UserRole>(
              value: _role,
              dropdownColor: AppColors.surfaceElevated,
              decoration: const InputDecoration(labelText: 'الدور'),
              items: <DropdownMenuItem<UserRole>>[
                for (final role in UserRole.values)
                  DropdownMenuItem<UserRole>(
                    value: role,
                    child: Text(role.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  setState(() => _role = value);
                }
              },
            ),
            const SizedBox(height: 14),
            if (isNew)
              PasswordField(
                controller: _password,
                label: 'كلمة المرور الافتراضية',
                hint: 'سلّمها للموظف شفهيًا',
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Checkbox(
                    value: _resetPassword,
                    onChanged: (value) =>
                        setState(() => _resetPassword = value ?? false),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(
                        () => _resetPassword = !_resetPassword,
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'إعادة تعيين كلمة المرور',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'يفرض تغيير كلمة المرور عند الدخول التالي',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            if (_resetPassword) ...<Widget>[
              const SizedBox(height: 12),
              PasswordField(
                controller: _password,
                label: 'كلمة المرور الجديدة',
              ),
            ],
            const SizedBox(height: 14),
            AppTextField(
              controller: _pin,
              label: 'رقم الموظف (PIN) — اختياري',
              hint: 'من 4 إلى 6 أرقام للدخول السريع',
              icon: Icons.pin_outlined,
              keyboardType: TextInputType.number,
            ),
            if (!isNew && widget.existing!.pinHash != null) ...<Widget>[
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Checkbox(
                    value: _clearPin,
                    onChanged: (value) =>
                        setState(() => _clearPin = value ?? false),
                  ),
                  const Expanded(
                    child: Text(
                      'إلغاء رقم الموظف الحالي',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                GradientButton(
                  compact: true,
                  onPressed: _busy ? null : _save,
                  isLoading: _busy,
                  child: Text(isNew ? 'إنشاء الحساب' : 'حفظ'),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}
