import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';

import '../data/settings.dart';

/// غيّر الاسم إلى 'Cairo' بعد إضافة الخط في pubspec.yaml
const String kFontFamily = 'Segoe UI';
const List<String> kFontFallback = ['Tahoma', 'Arial', 'Noto Sans Arabic'];

/// Design tokens — Dark Gaming Glass
class C {
  static const bg = Color(0xFF04070F);
  static const bg2 = Color(0xFF070D1F);
  static const navy = Color(0xFF0B1534);
  static const surface = Color(0xFF0E1A3A);
  static const surfaceHi = Color(0xFF14254F);
  static const line = Color(0x1FFFFFFF); // 12% white
  static const lineHi = Color(0x33FFFFFF);
  static const blue = Color(0xFF2E7CF6);
  static const electric = Color(0xFF3D8BFF);
  static const cyan = Color(0xFF00D4FF);
  static const text = Color(0xFFF2F6FF);
  static const text2 = Color(0xFFA9BAD9);
  static const text3 = Color(0xFF6F84AD);
  static const green = Color(0xFF2EE6A8);
  static const amber = Color(0xFFFFB340);
  static const red = Color(0xFFFF5C7A);
  static const violet = Color(0xFF8B7CFF);

  static const brand = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF00D4FF), Color(0xFF2E7CF6)],
  );
}

class R {
  static const s = 10.0;
  static const m = 16.0;
  static const l = 22.0;
  static const xl = 30.0;
}

class T {
  static const _feat = [FontFeature.tabularFigures()];
  static TextStyle _b(double size, FontWeight w, Color c, {double h = 1.45, double ls = 0}) => TextStyle(
      fontFamily: kFontFamily,
      fontFamilyFallback: kFontFallback,
      fontSize: size,
      fontWeight: w,
      color: c,
      height: h,
      letterSpacing: ls);

  static final display = _b(40, FontWeight.w800, C.text, h: 1.2);
  static final h1 = _b(28, FontWeight.w800, C.text, h: 1.3);
  static final h2 = _b(21, FontWeight.w700, C.text, h: 1.35);
  static final h3 = _b(17, FontWeight.w700, C.text);
  static final body = _b(15, FontWeight.w500, C.text);
  static final bodyDim = _b(15, FontWeight.w500, C.text2);
  static final small = _b(13, FontWeight.w500, C.text2);
  static final tiny = _b(12, FontWeight.w600, C.text3, ls: 0.2);
  static final label = _b(13, FontWeight.w700, C.text2);
  static final btn = _b(15, FontWeight.w700, C.text);

  /// أرقام ثابتة العرض (لا تهتز مع تغيّر الثواني)
  static TextStyle num(double size, {Color color = C.text, FontWeight w = FontWeight.w800}) =>
      _b(size, w, color, h: 1.15).copyWith(fontFeatures: _feat);
}

ThemeData buildTheme() {
  final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
  final scheme = ColorScheme.fromSeed(
    seedColor: C.blue,
    brightness: Brightness.dark,
  ).copyWith(
    primary: C.electric,
    secondary: C.cyan,
    surface: C.surface,
    error: C.red,
    onSurface: C.text,
  );
  OutlineInputBorder ob(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(R.m), borderSide: BorderSide(color: c, width: w));
  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: C.bg,
    canvasColor: C.bg2,
    textTheme: base.textTheme.apply(fontFamily: kFontFamily, bodyColor: C.text, displayColor: C.text),
    dividerColor: C.line,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.white.withOpacity(.04),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(6),
      radius: const Radius.circular(8),
      thumbColor: WidgetStateProperty.all(Colors.white.withOpacity(.18)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withOpacity(.05),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      labelStyle: T.small,
      hintStyle: T.small.copyWith(color: C.text3),
      border: ob(C.line),
      enabledBorder: ob(C.line),
      focusedBorder: ob(C.cyan, 1.6),
      errorBorder: ob(C.red),
      focusedErrorBorder: ob(C.red, 1.6),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: C.surfaceHi,
      contentTextStyle: T.body,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(R.m), side: const BorderSide(color: C.lineHi)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
          color: C.surfaceHi, borderRadius: BorderRadius.circular(8), border: Border.all(color: C.line)),
      textStyle: T.small.copyWith(color: C.text),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? C.electric : Colors.white.withOpacity(.18)),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xF20B1634),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(R.m), side: const BorderSide(color: C.lineHi)),
      textStyle: T.body,
    ),
  );
}

/// خلفية البرنامج الحالية: الافتراضية المضمّنة أو صورة مخصصة اختارها الأدمن
/// من الإعدادات (مسار ملف على الجهاز). أي مسار غير موجود يرجع للافتراضية.
ImageProvider? appBackgroundImage() {
  final v = Settings.get('app_bg');
  if (v.isEmpty || v == 'default') return const AssetImage('assets/images/app_bg_default.webp');
  final f = File(v);
  if (f.existsSync()) return FileImage(f);
  return const AssetImage('assets/images/app_bg_default.webp');
}

/// خلفية الشاشة: تدرّج عميق + هالات ضوئية ثابتة (بدون أي تكلفة أداء).
/// إن مُرّرت صورة خلفية تُرسم تحت الهالات مع طبقة تعتيم ليبقى النص مقروءًا.
class AuroraBackground extends StatelessWidget {
  final Widget child;
  final ImageProvider? backgroundImage;
  final double dim;
  const AuroraBackground({super.key, required this.child, this.backgroundImage, this.dim = .55});
  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      const Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0xFF050A18), C.bg]),
      ))),
      if (backgroundImage != null) ...[
        Positioned.fill(child: Image(image: backgroundImage!, fit: BoxFit.cover)),
        Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: Colors.black.withOpacity(dim.clamp(0.0, .9))))),
      ],
      Positioned(top: -220, right: -160, child: _orb(620, C.blue, .30)),
      Positioned(bottom: -260, left: -180, child: _orb(680, C.cyan, .14)),
      Positioned(top: 260, left: 140, child: _orb(380, C.violet, .10)),
      Positioned.fill(child: child),
    ]);
  }

  Widget _orb(double size, Color c, double a) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(colors: [c.withOpacity(a), c.withOpacity(0)])),
        ),
      );
}

/// بطاقة زجاجية: blur اختياري + حد متدرّج + إضاءة علوية + ظل ناعم
class Glass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool blur;
  final Color? tint;
  final Color? glow;
  const Glass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = R.l,
    this.blur = false,
    this.tint,
    this.glow,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            (tint ?? Colors.white).withOpacity(tint == null ? .075 : .16),
            (tint ?? Colors.white).withOpacity(tint == null ? .03 : .05),
          ],
        ),
        border: Border.all(color: Colors.white.withOpacity(.10)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(.35), blurRadius: 28, offset: const Offset(0, 14)),
          if (glow != null) BoxShadow(color: glow!.withOpacity(.22), blurRadius: 34, spreadRadius: -6),
        ],
      ),
      child: child,
    );
    if (!blur) return box;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22), child: box),
    );
  }
}
