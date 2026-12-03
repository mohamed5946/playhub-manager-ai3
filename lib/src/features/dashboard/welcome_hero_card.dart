import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/widgets/gamepad_painter.dart';

/// بطاقة الترحيب أعلى لوحة التحكم — مثل لوحة التصميم المعتمدة:
/// تحية + اسم المستخدم المسجّل + دوره، وبجانبها كونسول ويد تحكم
/// بتوهّج أزرق على تدرّج داكن.
class WelcomeHeroCard extends StatelessWidget {
  const WelcomeHeroCard({
    super.key,
    required this.userName,
    required this.roleLabel,
    required this.dateText,
    required this.onShowDevices,
  });

  final String userName;
  final String roleLabel;
  final String dateText;
  final VoidCallback onShowDevices;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 760;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: <Color>[
            Color(0xFF16264D),
            Color(0xFF0F1D3A),
            Color(0xFF0B1220),
          ],
        ),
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
        children: <Widget>[
          Positioned(
            top: -60,
            left: -40,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accent.withOpacity(0.16),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _greeting(),
                        style: const TextStyle(
                          color: AppColors.accent,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: AppColors.primary.withOpacity(0.4),
                              ),
                            ),
                            child: Text(
                              roleLabel,
                              style: const TextStyle(
                                color: AppColors.primaryLight,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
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
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        onPressed: onShowDevices,
                        icon: const Icon(Icons.sports_esports, size: 18),
                        label: const Text('عرض الأجهزة'),
                      ),
                    ],
                  ),
                ),
                if (!compact) ...<Widget>[
                  const SizedBox(width: 16),
                  const Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      const CustomPaint(
                        size: Size(96, 150),
                        painter: ConsolePainter(),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: FloatingWidget(
                          amplitude: 5,
                          duration: const Duration(milliseconds: 2400),
                          child: const CustomPaint(
                            size: Size(150, 94),
                            painter: GamepadPainter(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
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
