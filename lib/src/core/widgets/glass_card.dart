import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_colors.dart';

/// بطاقة زجاجية مصقولة (Apple Liquid Glass): تعبئة بيضاء شفافة فوق
/// الخلفية السوداء، حد فاتح + حافة علوية ألمع (لمعة)، تمويه، وظل ناعم.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.borderColor,
    this.glow = false,
    this.background,
    this.radius = 24,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final bool glow;
  final Color? background;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final border = borderColor ?? AppColors.glassBorder;
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: background,
            gradient: background == null
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Colors.white.withOpacity(0.09),
                      Colors.white.withOpacity(0.06),
                    ],
                  )
                : null,
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: border.withOpacity(glow ? 0.95 : 0.85),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: glow
                    ? AppColors.accent.withOpacity(0.28)
                    : Colors.black.withOpacity(0.40),
                blurRadius: glow ? 22 : 24,
                spreadRadius: glow ? -6 : 0,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            children: <Widget>[
              // حافة علوية لامعة.
              Positioned(
                top: 0,
                left: 18,
                right: 18,
                height: 1,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[
                        Colors.transparent,
                        AppColors.glassTopEdge,
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );

    if (onTap == null) {
      return card;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        splashColor: AppColors.accent.withOpacity(0.12),
        highlightColor: AppColors.accent.withOpacity(0.06),
        child: card,
      ),
    );
  }
}
