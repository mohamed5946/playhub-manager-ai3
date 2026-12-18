import 'package:flutter/material.dart';

import '../data/settings.dart';
import '../features/auth/login_scene.dart';
import 'theme.dart';

/// خلفية البرنامج (19 ديسمبر 2026): خلفية صفحة الدخول المتحركة زي ما
/// هي — نجوم وسُدم وأشكال △○✕□ وأرضية شبكية — من غير الستة لعيبة،
/// وفي النص رونالدو بظهره عامل احتفاله مندمجًا في الخلفية باهتًا
/// (مش كارت)، وطبقة تعتيم خفيفة فوقه عشان النصوص والكروت واضحة.
/// خفيفة: رسّام واحد في RepaintBoundary ودورة 14 ثانية زي الدخول.
/// لو الأدمن اختار صورة خلفية مخصصة من الإعدادات تفضل هي المعروضة.
class AnimatedAppBackground extends StatefulWidget {
  final Widget child;
  const AnimatedAppBackground({super.key, required this.child});

  @override
  State<AnimatedAppBackground> createState() => _AnimatedAppBackgroundState();
}

class _AnimatedAppBackgroundState extends State<AnimatedAppBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _phase = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final custom = Settings.get('app_bg');
    if (custom.isNotEmpty && custom != 'default') {
      return AuroraBackground(
        backgroundImage: appBackgroundImage(),
        dim: (Settings.getD('app_bg_dim') / 100).clamp(0.0, .9),
        child: widget.child,
      );
    }
    return Stack(children: [
      Positioned.fill(
        child: AnimatedBuilder(
          animation: _phase,
          builder: (_, __) => LoginSceneBackground(
            phase: _phase.value,
            mouse: Offset.zero,
          ),
        ),
      ),
      // رونالدو بظهره في النص، مندمج: مزج screen يذيب الأسود،
      // وشفافية هادية وقناع يذيب الحواف فلا يظهر كصورة أو كارت.
      Positioned.fill(
        child: IgnorePointer(
          child: Center(
            child: ShaderMask(
              shaderCallback: (rect) => const RadialGradient(
                radius: .72,
                colors: [Colors.white, Colors.transparent],
                stops: [.55, 1],
              ).createShader(rect),
              blendMode: BlendMode.dstIn,
              child: Opacity(
                opacity: .34,
                child: Image.asset(
                  'assets/images/ronaldo_back.webp',
                  height: MediaQuery.sizeOf(context).height * .92,
                  fit: BoxFit.contain,
                  colorBlendMode: BlendMode.screen,
                ),
              ),
            ),
          ),
        ),
      ),
      // تعتيم خفيف فوق المشهد كله لقراءة واضحة للنصوص والكروت.
      const Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(color: Color(0x59000000)),
          ),
        ),
      ),
      Positioned.fill(child: widget.child),
    ]);
  }
}
