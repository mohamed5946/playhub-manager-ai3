import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/widgets/filter_dropdown.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/password_field.dart';
import '../../data/models/user.dart';
import '../../data/models/user_role.dart';
import '../auth/auth_controller.dart';
import 'settings_providers.dart';

/// فتح الإعدادات باسم مدير وكلمة مروره — بحجم نافذة الفاتورة نفسها.
class AdminUnlockDialog extends ConsumerStatefulWidget {
  const AdminUnlockDialog({super.key});

  @override
  ConsumerState<AdminUnlockDialog> createState() => _AdminUnlockDialogState();
}

class _AdminUnlockDialogState extends ConsumerState<AdminUnlockDialog> {
  final TextEditingController _password = TextEditingController();

  int? _selectedUserId;

  String? _error;

  bool _busy = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  List<User> _unlockable(List<User> users) => users
      .where((user) =>
          user.isActive &&
          (user.role == UserRole.owner || user.role == UserRole.manager))
      .toList();

  User? _selectedUser(List<User> users, int? id) {
    if (id == null) {
      return null;
    }
    for (final user in users) {
      if (user.id == id) {
        return user;
      }
    }
    return null;
  }

  Future<void> _submit() async {
    var id = _selectedUserId;
    if (id == null) {
      final users = ref.read(userListProvider).valueOrNull;
      final unlockable = users == null ? const <User>[] : _unlockable(users);
      if (unlockable.isEmpty) {
        setState(() => _error = 'لا يوجد مدير نشط');
        return;
      }
      id = unlockable.first.id;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .unlockSettings(id, _password.text);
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
    final usersAsync = ref.watch(userListProvider);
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
                    Icon(Icons.lock_outline,
                        color: AppColors.accent, size: 20),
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
                  'الإعدادات محمية — اختر اسم المدير وأدخل كلمة مروره.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 18),
                usersAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(),
                  ),
                  error: (error, stack) => Text(
                    'تعذّر تحميل المديرين: $error',
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 13,
                    ),
                  ),
                  data: (users) {
                    final unlockable = _unlockable(users);
                    final currentId = ref
                        .read(authControllerProvider)
                        .valueOrNull
                        ?.user
                        ?.id;
                    final effectiveId = _selectedUserId ??
                        (unlockable.any((user) => user.id == currentId)
                            ? currentId
                            : (unlockable.isEmpty
                                ? null
                                : unlockable.first.id));
                    final selected = _selectedUser(unlockable, effectiveId);
                    return Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilterDropdown<int>(
                        label: 'المدير',
                        valueLabel: selected == null
                            ? '—'
                            : (selected.displayName.isEmpty
                                ? selected.username
                                : selected.displayName),
                        currentValue: effectiveId,
                        entries: <FilterEntry<int>>[
                          for (final user in unlockable)
                            FilterEntry<int>.item(
                              value: user.id,
                              label: user.displayName.isEmpty
                                  ? user.username
                                  : user.displayName,
                            ),
                        ],
                        onSelected: (id) =>
                            setState(() => _selectedUserId = id),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                PasswordField(
                  controller: _password,
                  label: 'كلمة المرور',
                  autofocus: true,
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
                      child: const Text('فتح'),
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
