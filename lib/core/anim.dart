import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/settings.dart';
import 'format.dart';

/// معامل سرعة الحركة من الإعدادات: بطيئة 1.0 (الحركة الحالية)، متوسطة 0.65، سريعة 0.4.
/// تُقرأ لحظة بناء الحركة، فتسري على كل دخول/انتقال جديد بعد تغيير الإعداد.
double animScaleFor(String v) {
  switch (v) {
    case 'medium':
      return 0.65;
    case 'fast':
      return 0.4;
    default:
      return 1.0;
  }
}

double animScale() => animScaleFor(Settings.get('anim_speed'));

Duration scaledMs(int ms) => Duration(milliseconds: (ms * animScale()).round());

/// دخول متدرّج للعناصر: انزلاق + تلاشٍ، يتكرر عند كل فتح للشاشة (initState).
class Staggered extends StatelessWidget {
  final int index;
  final Widget child;
  final Offset from;
  const Staggered({super.key, required this.index, required this.child, this.from = const Offset(0, 22)});

  @override
  Widget build(BuildContext context) {
    final i = math.min(index, 14);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ((380 + i * 70) * animScale()).round()),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(from.dx * (1 - t), from.dy * (1 - t)), child: child),
      ),
    );
  }
}

/// رقم يصعد تدريجيًا إلى قيمته
class CountUp extends StatelessWidget {
  final double value;
  final TextStyle style;
  final String Function(double) format;
  final Duration duration;
  const CountUp({
    super.key,
    required this.value,
    required this.style,
    String Function(double)? format,
    this.duration = const Duration(milliseconds: 900),
  }) : format = format ?? _def;

  static String _def(double v) => num0(v);

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value),
      duration: Duration(milliseconds: (duration.inMilliseconds * animScale()).round()),
      curve: Curves.easeOutExpo,
      builder: (_, v, __) => Text(format(v), style: style),
    );
  }
}

/// عمود ينمو من الأسفل إلى الأعلى
class GrowBar extends StatelessWidget {
  final double fraction; // 0..1
  final double height;
  final Color color;
  final double width;
  const GrowBar({super.key, required this.fraction, required this.height, this.color = const Color(0xFF3D8BFF), this.width = 14});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: width,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: fraction.clamp(0.0, 1.0)),
          duration: scaledMs(900),
          curve: Curves.easeOutCubic,
          builder: (_, v, __) => Container(
            height: math.max(3, height * v),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [color.withOpacity(.45), color],
              ),
              boxShadow: [BoxShadow(color: color.withOpacity(.35), blurRadius: 12)],
            ),
          ),
        ),
      ),
    );
  }
}

/// انتقال بين الشاشات: تلاشٍ + انزلاق طفيف + تكبير بسيط (بدون ظهور مفاجئ)
class ScreenSwitcher extends StatelessWidget {
  final Widget child;
  final Object screenKey;
  const ScreenSwitcher({super.key, required this.child, required this.screenKey});

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: scaledMs(360),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, .02), end: Offset.zero).animate(a),
          child: ScaleTransition(scale: Tween(begin: .985, end: 1.0).animate(a), child: c),
        ),
      ),
      layoutBuilder: (cur, prev) => Stack(children: [...prev, if (cur != null) cur]),
      child: KeyedSubtree(key: ValueKey(screenKey), child: child),
    );
  }
}

/// مسار انتقال للشاشات الكاملة (تسجيل الدخول ← الشاشة الرئيسية)
Route<T> fadeRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: scaledMs(420),
      reverseTransitionDuration: scaledMs(260),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: SlideTransition(
          position: Tween(begin: const Offset(0, .03), end: Offset.zero)
              .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );

/// نبضة خفيفة لحالات "يعمل"
class Pulse extends StatefulWidget {
  final Widget child;
  const Pulse({super.key, required this.child});
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: Tween(begin: .55, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut)), child: widget.child);
}
