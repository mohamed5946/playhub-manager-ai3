import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/blurred_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/staggered_list.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/user.dart';
import '../../../providers.dart';
import '../settings_providers.dart';
import '../employee_editor_dialog.dart';
import '../../auth/auth_controller.dart';

/// تبويب الموظفين والصلاحيات.
class EmployeesTab extends ConsumerWidget {
  const EmployeesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(userListProvider);

    return AppBackground(
      child: users.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => EmptyState(
          icon: Icons.error_outline,
          title: 'تعذّر تحميل الموظفين',
          message: error.toString(),
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.group_outlined,
              title: 'لا يوجد موظفون',
              message: 'أنشئ حساب موظف ليعمل على الجلسات والبيع.',
            );
          }
          return _List(users: list);
        },
      ),
    );
  }
}

class _List extends ConsumerWidget {
  const _List({required this.users});

  final List<User> users;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            GradientButton(
              compact: true,
              onPressed: () async {
                final created = await showBlurredDialog<bool>(
                  context: context,
                  builder: (_) => const EmployeeEditorDialog(),
                );
                if (created == true) {
                  ref.invalidate(userListProvider);
                }
              },
              icon: Icons.person_add_alt,
              child: const Text('إنشاء حساب موظف'),
            ),
          ],
        ),
      ),
      for (var index = 0; index < users.length; index++)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: _UserRow(user: users[index]),
        ),
    ];

    return StaggeredListView(
      padding: const EdgeInsets.only(bottom: 110),
      itemCount: sections.length,
      itemBuilder: (context, index) => sections[index],
    );
  }
}

class _UserRow extends ConsumerWidget {
  const _UserRow({required this.user});

  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = user.isLocked;

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: <Widget>[
          UserAvatar(
            photoPath: user.photoPath,
            displayName: user.displayName.isEmpty
                ? user.username
                : user.displayName,
            radius: 17,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  user.displayName.isEmpty ? user.username : user.displayName,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${user.username} • ${user.role.label}${user.mustChangePassword ? ' • يجب تغيير كلمة المرور' : ''}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                if (locked)
                  const Text(
                    'الحساب مقفل بعد محاولات فاشلة',
                    style: TextStyle(color: AppColors.danger, fontSize: 11.5),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'تعديل',
            onPressed: () async {
              final saved = await showBlurredDialog<bool>(
                context: context,
                builder: (_) => EmployeeEditorDialog(existing: user),
              );
              if (saved == true) {
                ref.invalidate(userListProvider);
              }
            },
            icon: const Icon(Icons.edit_outlined, size: 18),
            color: AppColors.textSecondary,
          ),
          IconButton(
            tooltip: user.isActive ? 'تعطيل' : 'تفعيل',
            onPressed: () async {
              await ref
                  .read(userRepositoryProvider)
                  .updateUser(user.id, isActive: !user.isActive);
              await ref.read(auditServiceProvider).record(
                    action: user.isActive ? 'تعطيل موظف' : 'تفعيل موظف',
                    actor: ref
                            .read(authControllerProvider)
                            .valueOrNull
                            ?.user
                            ?.username ??
                        '—',
                    actorUserId: ref
                        .read(authControllerProvider)
                        .valueOrNull
                        ?.user
                        ?.id,
                    entityType: 'user',
                    entityId: user.id,
                    details: user.username,
                    beforeJson: <String, Object?>{'is_active': user.isActive},
                    afterJson: <String, Object?>{'is_active': !user.isActive},
                  );
              ref.invalidate(userListProvider);
            },
            icon: Icon(
              user.isActive
                  ? Icons.person_off_outlined
                  : Icons.person_add_alt_outlined,
              size: 19,
            ),
            color: user.isActive ? AppColors.danger : AppColors.success,
          ),
        ],
      ),
    );
  }
}
