import 'package:flutter/material.dart';

import '../app_colors.dart';

/// خلفية التطبيق: أسود مسطح (Apple systemBackground #000000) مع لمعة
/// رمادية داكنة خافتة جدًا في الأعلى — بلا أي لون أو تدرج أو توهج.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.background,
      child: Stack(
        children: <Widget>[
          Positioned(
            top: -180,
            right: -120,
            child: Container(
              width: 520,
              height: 520,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    Colors.white.withOpacity(0.04),
                    Colors.white.withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
