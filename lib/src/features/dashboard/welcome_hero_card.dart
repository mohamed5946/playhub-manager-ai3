import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/widgets/user_avatar.dart';

/// بطاقة الترحيب أعلى لوحة التحكم — مثل الصورة المرجعية:
/// صورة الـ PS5 الحقيقية خلفيةً، فوقها تحية + اسم المستخدم المسجّل ودوره،
/// وشارة «متصل الآن»، وزر «عرض الأجهزة».
/// الصورة مدمجة في التصميم بتدرّج داكن يخفي حافتها — بلا مظهر ملصوق.
/// النقر على صورة المستخدم يفتح صفحة الحساب (AC1).
class WelcomeHeroCard extends StatelessWidget {
  const WelcomeHeroCard({
    super.key,
    required this.userName,
    required this.roleLabel,
    required this.dateText,
    required this.onShowDevices,
    this.photoPath,
    this.onAvatarTap,
  });

  final String userName;
  final String roleLabel;
  final String dateText;
  final VoidCallback onShowDevices;
  final String? photoPath;
  final VoidCallback? onAvatarTap;

  @override
  Widget build(BuildContext context) {
    // بطاقة مدمجة: ارتفاعها نحو خُمس عرضها (190–240px عند 1280px)،
    // فتبقى المشهد واضحًا بلا قصّ وبلا فراغات.
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final height = (width / 5).clamp(190.0, 240.0);
        return SizedBox(
          height: height,
          child: _HeroBody(
            userName: userName,
            roleLabel: roleLabel,
            dateText: dateText,
            onShowDevices: onShowDevices,
            photoPath: photoPath,
            onAvatarTap: onAvatarTap,
          ),
        );
      },
    );
  }
}

class _HeroBody extends StatelessWidget {
  const _HeroBody({
    required this.userName,
    required this.roleLabel,
    required this.dateText,
    required this.onShowDevices,
    this.photoPath,
    this.onAvatarTap,
  });

  final String userName;
  final String roleLabel;
  final String dateText;
  final VoidCallback onShowDevices;
  final String? photoPath;
  final VoidCallback? onAvatarTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.outline),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.primary.withOpacity(0.18),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset(
            'assets/images/dashboard_hero.jpg',
            fit: BoxFit.cover,
          ),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerRight,
                end: Alignment.centerLeft,
                colors: <Color>[
                  Color(0xF20B1220),
                  Color(0xB30B1220),
                  Color(0x400B1220),
                  Color(0x260B1220),
                ],
                stops: <double>[0.0, 0.45, 0.75, 1.0],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    GestureDetector(
                      onTap: onAvatarTap,
                      child: UserAvatar(
                        photoPath: photoPath,
                        displayName: userName,
                        radius: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            userName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            roleLabel,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.35),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: AppColors.success.withOpacity(0.5),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.circle,
                            size: 8,
                            color: AppColors.success,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'متصل الآن',
                            style: TextStyle(
                              color: AppColors.success,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  _greeting(),
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                const Text(
                  'مرحباً بك في PlayHub Manager',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 1),
                const Text(
                  'إدارة احترافية لمحل الألعاب',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    ElevatedButton.icon(
                      onPressed: onShowDevices,
                      icon: const Icon(Icons.sports_esports, size: 16),
                      label: const Text('عرض الأجهزة'),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        dateText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) {
      return 'صباح الخير';
    }
    if (hour < 17) {
      return 'نهارك سعيد';
    }
    return 'مساء الخير';
  }
}
