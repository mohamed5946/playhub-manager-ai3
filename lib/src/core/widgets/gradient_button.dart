import 'package:flutter/material.dart';

import '../app_colors.dart';

/// زر أساسي بتدرّج أزرق (من لوحة التصميم المعتمدة) —
///
/// يُستخدم للأزرار الرئيسية (دخول، دفع، حفظ) بدل الزر الملوّن
/// العادي، ليطابق تصميم المرجع.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
    this.enabled = true,
    this.isLoading = false,
    this.height = 48,
    this.fontSize = 15,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final IconData? icon;
  final bool enabled;
  final bool isLoading;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final active = enabled && !isLoading && onPressed != null;
    return Semantics(
      button: true,
      enabled: active,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: active
                ? const LinearGradient(
                    colors: AppColors.primaryGradient,
                    begin: Alignment.centerRight,
                    end: Alignment.centerLeft,
                  )
                : null,
            color: active ? null : AppColors.surfaceHighest,
            borderRadius: BorderRadius.circular(12),
            boxShadow: active
                ? <BoxShadow>[
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.4),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: InkWell(
            onTap: active ? onPressed : null,
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: height,
              child: Center(
                child: isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (icon != null) ...<Widget>[
                            Icon(icon, size: 19, color: Colors.white),
                            const SizedBox(width: 8),
                          ],
                          DefaultTextStyle(
                            style: TextStyle(
                              color: active
                                  ? Colors.white
                                  : AppColors.textDisabled,
                              fontSize: fontSize,
                              fontWeight: FontWeight.w700,
                            ),
                            child: child,
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
