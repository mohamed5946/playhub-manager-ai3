import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';

import '../data/settings.dart';

/// غيّر الاسم إلى 'Cairo' بعد إضافة الخط في pubspec.yaml
const String kFontFamily = 'Segoe UI';
const List<String> kFontFallback = ['Tahoma', 'Arial', 'Noto Sans Arabic'];

/// اسم البرنامج كما يظهر للمستخدم: عنوان النافذة وعنوان التطبيق وداخل الواجهة.
/// (اسم الحزمة/الملف التنفيذي playhub_manager يبقى كما هو — لا يظهر للمستخدم.)
const String kAppTitle = 'PlayHub Manager';

/// خريطة ألوان Apple الدلالية الموحدة (v1.3.7 — هوية Apple، وضع غامق) — لون واحد لكل معنى في البرنامج كله:
/// - [primary] هوية البرنامج والتفاعل (اختيار، تركيز، روابط، سلسلة رسم أساسية).
/// - [success] نجاح/زين (متاح، مطابق، صافي موجب، نزول مصروفات/مرتجعات).
/// - [danger] خطر/سيئ (عجز، فشل، نزول إيراد، حذف).
/// - [warning] تحذير/انتظار (اقتراب انتهاء، مخزون منخفض، بانتظار الدفع).
/// - المحايد [text]/[text2]/[text3]/[surface]/[line] للنصوص والخلفيات والحدود.
/// لا يُستخدم لون زخرفي خارج هذه الخريطة في الشارات والحالات والرسوم؛
/// [violet] يبقى متاحًا كاسم قديم فقط ولا يُستخدم لمعنى جديد.
class C {
  static const bg = Color(0xFF000000); // Apple systemBackground (dark)
  static const bg2 = Color(0xFF1C1C1E); // Apple secondarySystemBackground
  static const navy = Color(0xFF1C1C1E);
  static const surface = Color(0xFF1C1C1E);
  static const surfaceHi = Color(0xFF2C2C2E); // Apple tertiarySystemBackground
  // سطح الكارت الموحد الغامق (طلب محمد 18 ديسمبر): كل الكروت بلون واحد،
  // واللون الدلالي في الأيقونة/الشارة/النص الصغير فقط لا خلفية الكارت.
  static const card = Color(0xFF1C1C1E);
  static const cardTop = Color(0xFF2C2C2E);
  static const cardBottom = Color(0xFF1C1C1E);
  static const line = Color(0xA6545458); // Apple separator rgba(84,84,88,0.65)
  static const lineHi = Color(0xCC545458); // فاصل Apple أفتح
  static const text = Color(0xFFFFFFFF); // Apple label
  static const text2 = Color(0x99EBEBF5); // Apple secondaryLabel rgba(235,235,245,0.60)
  static const text3 = Color(0x4DEBEBF5); // Apple tertiaryLabel rgba(235,235,245,0.30)

  // المعاني الدلالية — استخدم هذه الأسماء في أي كود جديد.
  static const primary = Color(0xFF0A84FF); // Apple systemBlue (dark) — هوية/تفاعل
  static const primaryDeep = Color(0xFF0A84FF); // تعبئة الأزرار الأساسية
  static const primarySoft = Color(0xFF64D2FF); // Apple systemTeal/Cyan للرسوم عند الحاجة
  static const success = Color(0xFF30D158); // Apple systemGreen (dark)
  static const danger = Color(0xFFFF453A); // Apple systemRed (dark)
  static const warning = Color(0xFFFF9F0A); // Apple systemOrange (dark)
  static const neutral = text2;
  static const neutralFaint = text3;

  // أسماء قديمة بنفس القيم — توافق مع الشاشات القائمة، لا تُستخدم لمعنى جديد.
  static const blue = primaryDeep;
  static const electric = primarySoft;
  static const cyan = primary;
  static const green = success;
  static const amber = warning;
  static const red = danger;
  static const violet = Color(0xFFBF5AF2); // Apple systemPurple (dark)

  static const brand = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [primary, primaryDeep],
  );
}

/// معنى اتجاه التغيّر في شارة/رقم مقارن (v1.3.7):
/// [higherIsGood] للإيراد والمبيعات، [lowerIsGood] للمصروفات والمرتجعات والتكلفة.
enum DeltaMeaning { higherIsGood, lowerIsGood }

/// لون شارة التغيّر حسب المعنى لا حسب الاتجاه وحده:
/// نزول المصروفات/المرتجعات أخضر، ونزول الإيراد أحمر، والصفر محايد.
Color deltaColor(num change, {DeltaMeaning meaning = DeltaMeaning.higherIsGood}) {
  if (change == 0) return C.neutralFaint;
  final good = meaning == DeltaMeaning.higherIsGood ? change > 0 : change < 0;
  return good ? C.success : C.danger;
}

/// توكنز الزجاج (v1.3.7 — Liquid Glass نضيف شفاف يلمع):
/// شفافية أوضح وحواف لامعة ولمعة قطرية خفيفة على كل سطح زجاجي،
/// والبلور الحقيقي على الأسطح العايمة والحوارات فقط حفاظًا على الأداء.
/// اللمعة بيضاء محايدة دائمًا — بلا سواد وبلا ألوان مبهرجة —
/// والنص فوقها يبقى [C.text]/[C.text2] بتباين عالٍ.
class G {
  /// تعبئة السطح الزجاجي: أفتح من فوق وتقلّ لتحت (شفافية واضحة لا تعتيم).
  static const fillTop = 0.08;
  static const fillBottom = 0.03;

  /// تعبئة الزجاج الملوّن (tint) للحوارات — أعمق قليلًا لقراءة مريحة.
  static const tintTop = 0.16;
  static const tintBottom = 0.07;

  /// حدّ السطح كله، وخط اللمعة على الحافة العلوية (specular highlight).
  static const edge = Color(0x2EFFFFFF); // 18% white
  static const specular = Color(0x8CFFFFFF); // 55% white، يتلاشى عند الطرفين

  /// لمعة قطرية على وجه السطح: تبدأ خفيفة وتختفي قبل المنتصف.
  static const sheen = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0x1AFFFFFF), Color(0x05FFFFFF), Color(0x00FFFFFF)],
    stops: [0.0, 0.38, 0.62],
  );

  /// بلور خفيف للأسطح العايمة والحوارات والقوائم المنبثقة فقط —
  /// الخلفية تبقى باينة من وراه، والنص فوقه عالي التباين.
  static const blur = 14.0;

  /// ظل السطح الزجاجي وتوهّجه الاختياري بلون المعنى.
  static const shadow = Color(0x59000000);
}

class R {
  static const s = 12.0;
  static const m = 16.0;
  static const l = 24.0;
  static const xl = 32.0;
}

/// نظام المسافات الموحد (v1.3.7): كل فراغ في البرنامج من هذه الدرجات
/// فقط — 4/8/12/16/24/32 — فتتناسق الكروت والأزرار والخطوط في كل صفحة.
class SP {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  /// حشوة الصفحة الموحدة وحشوة الكارت الموحدة وفجوة الشبكة الموحدة.
  static const page = 32.0;
  static const card = 24.0;
  static const gap = 16.0;
  /// ارتفاعا الأزرار الموحدان في البرنامج كله.
  static const btnH = 48.0;
  static const btnBigH = 56.0;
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
    seedColor: C.primaryDeep,
    brightness: Brightness.dark,
  ).copyWith(
    primary: C.primarySoft,
    secondary: C.primary,
    surface: C.surface,
    error: C.danger,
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
      thickness: WidgetStateProperty.all(7),
      radius: const Radius.circular(8),
      interactive: true,
      thumbColor: WidgetStateProperty.resolveWith(
          (s) => Colors.white.withOpacity(s.contains(WidgetState.hovered) ? .42 : .28)),
      trackColor: WidgetStateProperty.all(Colors.white.withOpacity(.05)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white.withOpacity(.05),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      labelStyle: T.small,
      hintStyle: T.small.copyWith(color: C.text3),
      border: ob(C.line),
      enabledBorder: ob(C.line),
      focusedBorder: ob(C.primary, 1.6),
      errorBorder: ob(C.danger),
      focusedErrorBorder: ob(C.danger, 1.6),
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
          (s) => s.contains(WidgetState.selected) ? C.primarySoft : Colors.white.withOpacity(.18)),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: const Color(0xF21C1C1E),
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
            colors: [Color(0xFF1C1C1E), C.bg]),
      ))),
      if (backgroundImage != null) ...[
        Positioned.fill(child: Image(image: backgroundImage!, fit: BoxFit.cover)),
        Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: Colors.black.withOpacity(dim.clamp(0.0, .9))))),
      ],
      Positioned(top: -220, right: -160, child: _orb(620, C.primaryDeep, .30)),
      Positioned(bottom: -260, left: -180, child: _orb(680, C.primary, .14)),
      Positioned(top: 260, left: 140, child: _orb(380, C.primarySoft, .10)),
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

/// سطح زجاجي (v1.3.7): شفافية أوضح + لمعة قطرية + حافة علوية لامعة
/// (specular) + حدّ مضيء خفيف. البلور الحقيقي اختياري ويُستخدم على
/// الأسطح العايمة والحوارات والقوائم فقط، فلا تتأثر سلاسة الشاشات.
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
    this.padding = const EdgeInsets.all(SP.card),
    this.radius = R.l,
    this.blur = false,
    this.tint,
    this.glow,
  });

  @override
  Widget build(BuildContext context) {
    // سطح موحد غامق لكل الكروت (18 ديسمبر): لا tint ولا glow يلوّنان
    // خلفية الكارت؛ المعنى الدلالي يبقى في الأيقونة والشارة والنص.
    final box = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [C.cardTop, C.cardBottom],
        ),
        border: Border.all(color: G.edge),
        boxShadow: const [
          BoxShadow(color: G.shadow, blurRadius: 28, offset: Offset(0, 14)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(children: [
          // اللمعة القطرية على وجه الزجاج — تحت المحتوى فلا تمسّ قراءة النص.
          const Positioned.fill(child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: G.sheen)))),
          Padding(padding: padding, child: child),
          // خط الحافة العلوية اللامع، يتلاشى عند الطرفين مثل انعكاس الضوء.
          Positioned(
            top: 0,
            left: radius * .7,
            right: radius * .7,
            height: 1.2,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    G.specular.withOpacity(0),
                    G.specular,
                    G.specular.withOpacity(0),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
    if (!blur) return box;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: G.blur, sigmaY: G.blur), child: box),
    );
  }
}
