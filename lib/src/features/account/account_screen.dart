import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/date_time_format.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/password_field.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_list.dart';
import '../../core/widgets/user_avatar.dart';
import '../auth/auth_controller.dart';
import 'account_controller.dart';
import '../../core/widgets/gradient_button.dart';

/// صفحة الحساب — تُفتح بالنقر على الصورة في بطاقة الترحيب أو الشريط
/// العلوي. ثلاث مناطق حفظ مستقلة: حفظ رئيسي (الصورة + الاسم)،
/// وزر خاص بكلمة المرور، وزر خاص برقم الموظف.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _nameController = TextEditingController();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _pinPasswordController = TextEditingController();
  final _pinController = TextEditingController();

  bool _nameInitialized = false;
  bool _savingProfile = false;
  bool _savingPassword = false;
  bool _savingPin = false;
  bool _clearPin = false;

  String? _profileError;
  String? _passwordError;
  String? _pinError;

  @override
  void dispose() {
    _nameController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _pinPasswordController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  void _showMessage(String message, {AppToastType type = AppToastType.info}) {
    showToast(context, message, type: type);
  }

  Future<void> _pickPhoto() async {
    try {
      await ref.read(accountControllerProvider.notifier).stagePhoto();
    } catch (error) {
      if (mounted) {
        setState(() => _profileError = error.toString());
      }
    }
  }

  Future<void> _saveProfile() async {
    setState(() {
      _savingProfile = true;
      _profileError = null;
    });
    final result = await ref
        .read(accountControllerProvider.notifier)
        .saveProfile(displayName: _nameController.text);
    if (!mounted) {
      return;
    }
    setState(() => _savingProfile = false);
    if (result.success) {
      _showMessage('تم حفظ بيانات حسابك', type: AppToastType.success);
    } else {
      setState(() => _profileError = result.message);
    }
  }

  Future<void> _deletePhoto() async {
    final result =
        await ref.read(accountControllerProvider.notifier).deletePhoto();
    if (!mounted) {
      return;
    }
    if (result.success) {
      _showMessage('تم حذف الصورة', type: AppToastType.success);
    } else {
      setState(() => _profileError = result.message);
    }
  }

  Future<void> _savePassword() async {
    setState(() {
      _savingPassword = true;
      _passwordError = null;
    });
    final result = await ref.read(authControllerProvider.notifier).changePassword(
          _newPasswordController.text,
          _confirmPasswordController.text,
          currentPassword: _currentPasswordController.text,
        );
    if (!mounted) {
      return;
    }
    setState(() => _savingPassword = false);
    if (result.success) {
      _currentPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      _showMessage('تم تغيير كلمة المرور', type: AppToastType.success);
    } else {
      setState(() => _passwordError = result.message);
    }
  }

  Future<void> _savePin() async {
    setState(() {
      _savingPin = true;
      _pinError = null;
    });
    final result = await ref.read(accountControllerProvider.notifier).changePin(
          currentPassword: _pinPasswordController.text,
          newPin: _clearPin ? null : _pinController.text,
          clearPin: _clearPin,
        );
    if (!mounted) {
      return;
    }
    setState(() => _savingPin = false);
    if (result.success) {
      _pinPasswordController.clear();
      _pinController.clear();
      setState(() => _clearPin = false);
      _showMessage(_clearPin ? 'تم إلغاء رقم الموظف' : 'تم تغيير رقم الموظف', type: AppToastType.success);
    } else {
      setState(() => _pinError = result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountControllerProvider);

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              _header(context),
              Expanded(
                child: account.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  error: (error, stack) => Center(
                    child: Text(
                      'تعذّر تحميل الحساب: $error',
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ),
                  data: (state) {
                    if (!_nameInitialized) {
                      _nameController.text = state.user.displayName;
                      _nameInitialized = true;
                    }
                    return _body(state);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_forward),
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              'حسابي',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(AccountState state) {
    final user = state.user;
    final staged = state.stagedPhotoBytes;
    final sections = <Widget>[
      GlassCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: <Widget>[
            Stack(
              alignment: Alignment.bottomLeft,
              children: <Widget>[
                if (staged != null)
                  CircleAvatar(
                    radius: 48,
                    backgroundImage: MemoryImage(staged),
                  )
                else
                  UserAvatar(
                    photoPath: user.photoPath,
                    displayName: user.displayName,
                    radius: 48,
                    fontSize: 38,
                  ),
                GestureDetector(
                  onTap: _pickPhoto,
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.surface,
                        width: 2,
                      ),
                    ),
                    child: const Icon(
                      Icons.camera_alt_outlined,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                TextButton.icon(
                  onPressed: _pickPhoto,
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: const Text('تغيير الصورة'),
                ),
                if (user.photoPath != null || staged != null)
                  TextButton.icon(
                    onPressed: _deletePhoto,
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('حذف الصورة'),
                    style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            AppTextField(
              controller: _nameController,
              label: 'الاسم المعروض',
              hint: 'الاسم الذي يظهر في البرنامج',
              icon: Icons.person_outline,
            ),
            const SizedBox(height: 12),
            _ReadOnlyRow(label: 'اسم المستخدم', value: user.username),
            const SizedBox(height: 6),
            const _ReadOnlyRow(
              label: 'ملحوظة',
              value: 'اسم المستخدم يغيّره المالك فقط',
            ),
            const SizedBox(height: 6),
            _ReadOnlyRow(label: 'الدور', value: user.role.label),
            const SizedBox(height: 6),
            _ReadOnlyRow(
              label: 'عضو منذ',
              value: formatDate(user.createdAt),
            ),
            const SizedBox(height: 6),
            _ReadOnlyRow(
              label: 'آخر دخول',
              value: user.lastLoginAt == null
                  ? '—'
                  : formatDateTime(user.lastLoginAt!),
            ),
            if (_profileError != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _profileError!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                GradientButton(
                  compact: true,
                  onPressed: _savingProfile ? null : _saveProfile,
                  isLoading: _savingProfile,
                  icon: Icons.save_outlined,
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      const SectionHeader(title: 'تغيير كلمة المرور'),
      GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            PasswordField(
              controller: _currentPasswordController,
              label: 'كلمة المرور الحالية',
            ),
            const SizedBox(height: 12),
            PasswordField(
              controller: _newPasswordController,
              label: 'كلمة المرور الجديدة',
              hint: '8 أحرف على الأقل',
            ),
            const SizedBox(height: 12),
            PasswordField(
              controller: _confirmPasswordController,
              label: 'تأكيد كلمة المرور الجديدة',
            ),
            if (_passwordError != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _passwordError!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                GradientButton(
                  compact: true,
                  onPressed: _savingPassword ? null : _savePassword,
                  isLoading: _savingPassword,
                  icon: Icons.lock_outline,
                  child: const Text('تغيير كلمة المرور'),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      const SectionHeader(title: 'رقم الموظف (PIN)'),
      GlassCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: <Widget>[
            PasswordField(
              controller: _pinPasswordController,
              label: 'كلمة المرور الحالية',
              hint: 'لازمة لتغيير رقم الموظف',
            ),
            const SizedBox(height: 12),
            if (!_clearPin)
              AppTextField(
                controller: _pinController,
                label: 'رقم الموظف الجديد (PIN)',
                hint: 'من 4 إلى 6 أرقام',
                icon: Icons.pin_outlined,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
              ),
            if (user.pinHash != null) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Checkbox(
                    value: _clearPin,
                    onChanged: (value) =>
                        setState(() => _clearPin = value ?? false),
                  ),
                  const Flexible(
                    child: Text(
                      'إلغاء رقم الموظف الحالي',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (_pinError != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _pinError!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                GradientButton(
                  compact: true,
                  onPressed: _savingPin ? null : _savePin,
                  isLoading: _savingPin,
                  icon: Icons.pin_outlined,
                  child: Text(
                    _clearPin ? 'إلغاء رقم الموظف' : 'تغيير رقم الموظف',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ];

    return StaggeredListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      itemCount: sections.length,
      itemBuilder: (context, index) => sections[index],
    );
  }
}

class _ReadOnlyRow extends StatelessWidget {
  const _ReadOnlyRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
