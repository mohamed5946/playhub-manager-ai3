import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_colors.dart';
import '../core/widgets/user_avatar.dart';
import '../features/account/account_screen.dart';
import '../features/auth/auth_controller.dart';

/// الشريط العلوي — الشعار واسم المستخدم المسجّل وزر الخروج.
/// يقرأ حالة المصادقة بنفسه، فتظهر الصورة والاسم الجديدان فور
/// تغييرهما من صفحة الحساب (AC2/AC4). النقر على شريحة المستخدم
/// يفتح صفحة الحساب (AC1).
class TopBar extends ConsumerWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).valueOrNull?.user;
    final userName = user?.displayName ?? user?.username ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 14, 0),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: AppColors.primaryGradient,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.sports_esports,
              size: 18,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            'PlayHub Manager',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          if (user != null)
            GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AccountScreen(),
                ),
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Row(
                  children: <Widget>[
                    UserAvatar(
                      photoPath: user.photoPath,
                      displayName: userName,
                      radius: 11,
                      fontSize: 10,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      userName,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          IconButton(
            tooltip: 'تسجيل الخروج',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).signOut();
            },
            icon: const Icon(Icons.logout, size: 19),
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
