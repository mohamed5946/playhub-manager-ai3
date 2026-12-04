import 'package:flutter/material.dart';

import '../app_colors.dart';

/// زر أساسي بتدرّج أزرق (من لوحة التصميم المعتمدة) —
///
/// يُستخدم للأزرار الرئيسية (دخول، دفع، حفظ) بدل الزر الملوّن
/// العادي، ليطابق تصميم المرجع.
///
/// `compact`: نسخة مدمجة بحجم المحتوى (ارتفاع 44، حواف 16) لأزرار
/// الصفحات والحوارات — لا تمتد بعرض الصفحة.
/// `secondary`: نسخة شبح (حدّ ملوّن ونص ملوّن بلا تعبئة) للإجراءات
/// الثانوية. الضغطة تصغّر الزر إلى 0.97.
class GradientButton extends StatefulWidget {
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.icon,
    this.enabled = true,
    this.isLoading = false,
    this.height = 48,
    this.fontSize = 15,
    this.compact = false,
    this.secondary = false,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final IconData? icon;
  final bool enabled;
  final bool isLoading;
  final double height;
  final double fontSize;
  final bool compact;
  final bool secondary;

  @override
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active =
        widget.enabled && !widget.isLoading && widget.onPressed != null;
    final height = widget.compact ? 44.0 : widget.height;
    const radius = 12.0;
    final textColor = widget.secondary
        ? AppColors.primaryLight
        : (active ? Colors.white : AppColors.textDisabled);
    final iconColor =
        widget.secondary ? AppColors.primaryLight : Colors.white;

    final button = Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: active && !widget.secondary
              ? const LinearGradient(
                  colors: AppColors.primaryGradient,
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                )
              : null,
          color: active
              ? (widget.secondary ? Colors.transparent : null)
              : AppColors.surfaceHighest,
          border: widget.secondary
              ? Border.all(color: AppColors.primary)
              : null,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: active && !widget.secondary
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
          onTap: active ? widget.onPressed : null,
          onHighlightChanged: (pressed) {
            if (mounted) {
              setState(() => _pressed = pressed);
            }
          },
          borderRadius: BorderRadius.circular(radius),
          child: SizedBox(
            height: height,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 16 : 0,
              ),
              child: Center(
                child: widget.isLoading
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
                          if (widget.icon != null) ...<Widget>[
                            Icon(widget.icon, size: 19, color: iconColor),
                            const SizedBox(width: 8),
                          ],
                          DefaultTextStyle(
                            style: TextStyle(
                              color: textColor,
                              fontSize: widget.fontSize,
                              fontWeight: FontWeight.w700,
                            ),
                            child: widget.child,
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: active,
      child: AnimatedScale(
        scale: _pressed && active ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        child: button,
      ),
    );
  }
}
