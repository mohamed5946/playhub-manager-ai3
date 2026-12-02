import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import 'app_logo.dart';

/// خطوط حركة حول الدراع الدوّار: ثلاثة أقواس متلاشية تطارد بعضها.
class _MotionLinesPainter extends CustomPainter {
  final double progress; // 0..1

  const _MotionLinesPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.40;
    final base = progress * 2 * math.pi;
    for (var i = 0; i < 3; i++) {
      final start = base + i * (2 * math.pi / 3);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        0.55,
        false,
        Paint()
          ..color = AppColors.accent.withOpacity(<double>[0.9, 0.55, 0.3][i])
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
    for (final angle in <double>[base + math.pi / 2, base + math.pi]) {
      canvas.drawCircle(
        center +
            Offset(math.cos(angle) * (radius + 6),
                math.sin(angle) * (radius + 6)),
        2.5,
        Paint()..color = Colors.white.withOpacity(0.7),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MotionLinesPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// مؤشر التحميل: دراع النيون الأخضر يدور مسطحًا في بعدين (مثل المروحة،
/// حول مركزه — دوران rotateZ فقط، بلا أي انقلاب ثلاثي الأبعاد)، مع
/// خطوط حركة واهتزاز خفيف.
class SpinningGamepadLoader extends StatefulWidget {
  /// عرض الدراع نفسه.
  final double size;

  const SpinningGamepadLoader({super.key, this.size = 96});

  @override
  State<SpinningGamepadLoader> createState() => _SpinningGamepadLoaderState();
}

class _SpinningGamepadLoaderState extends State<SpinningGamepadLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value;
        return Transform.translate(
          offset: Offset(0, -5 * math.sin(t * 2 * math.pi)),
          child: SizedBox(
            width: widget.size * 1.5,
            height: widget.size * 1.5,
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                CustomPaint(
                  size: Size.square(widget.size * 1.5),
                  painter: _MotionLinesPainter(t),
                ),
                Transform.rotate(
                  angle: t * 2 * math.pi,
                  child: AppLogo(size: widget.size),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// شاشة البداية: خلفية سوداء، دراع أخضر مضيء كبير يدور مسطحًا في بعدين،
/// اسم البرنامج بخط واضح كبير، ولمعة (شريط أبيض شفاف مائل يمر عبر
/// الشاشة) مثل لمعة شاشة التحميل في DeliveryFlow.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: <Widget>[
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                SpinningGamepadLoader(size: 120),
                SizedBox(height: 24),
                Text(
                  'PlayHub Manager',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          // اللمعة: شريط أبيض مائل يمر من اليسار إلى اليمين.
          AnimatedBuilder(
            animation: _shine,
            builder: (context, child) {
              final width = MediaQuery.of(context).size.width;
              final x = -140 + _shine.value * (width + 280);
              return Positioned(
                left: x,
                top: 0,
                bottom: 0,
                child: Transform.rotate(
                  angle: 0.35,
                  child: Container(
                    width: 80,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[
                          Colors.white.withOpacity(0.0),
                          Colors.white.withOpacity(0.14),
                          Colors.white.withOpacity(0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
