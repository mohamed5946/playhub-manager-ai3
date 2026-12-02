import 'package:flutter/material.dart';

import '../app_colors.dart';

/// بطاقة زجاجية بزوايا شفافة ولمسة Electric Blue.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
    this.borderColor,
    this.glow = false,
    this.background,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? borderColor;
  final bool glow;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final border = borderColor ?? AppColors.outline;
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background ?? AppColors.surface.withOpacity(0.86),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border.withOpacity(glow ? 0.95 : 0.75)),
        boxShadow: glow
            ? <BoxShadow>[
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.28),
                  blurRadius: 22,
                  spreadRadius: -6,
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: child,
    );

    if (onTap == null) {
      return content;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        splashColor: AppColors.primary.withOpacity(0.12),
        highlightColor: AppColors.primary.withOpacity(0.06),
        child: content,
      ),
    );
  }
}
