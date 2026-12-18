import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme.dart';

/// شاشة تحميل PlayHub (v1.3.7 — بند 12): دراع مرسوم بلمعة تنساب عليه
/// على ستايل تحميل DeliveryFlow، ثم تختفي وتسلّم لبوابة الدخول.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500))
    ..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    if (reduce) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onDone());
    }
    return Scaffold(
      backgroundColor: C.bg,
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.35),
            radius: 1.15,
            colors: [C.navy, C.bg],
          ),
        ),
        child: Center(
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final t = Curves.easeOutCubic.transform(_c.value);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Opacity(
                    opacity: t.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, 18 * (1 - t)),
                      child: CustomPaint(
                        size: const Size(240, 150),
                        painter: _ControllerPainter(shine: _c.value),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Opacity(
                    opacity: ((t - 0.25) / 0.75).clamp(0.0, 1.0),
                    child: const Text('PlayHub Manager',
                        style: TextStyle(
                            color: C.text,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4)),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: 180,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: _c.value,
                        minHeight: 4,
                        backgroundColor: C.line,
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(C.cyan),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// دراع تحكم زجاجي: جسم شفاف بحواف لامعة ولمعة قطرية تنساب.
class _ControllerPainter extends CustomPainter {
  _ControllerPainter({required this.shine});
  final double shine;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = Path()
      ..moveTo(w * 0.22, h * 0.18)
      ..quadraticBezierTo(w * 0.5, h * 0.02, w * 0.78, h * 0.18)
      ..quadraticBezierTo(w * 0.98, h * 0.30, w * 0.94, h * 0.72)
      ..quadraticBezierTo(w * 0.90, h * 0.98, w * 0.78, h * 0.94)
      ..quadraticBezierTo(w * 0.66, h * 0.90, w * 0.60, h * 0.72)
      ..lineTo(w * 0.40, h * 0.72)
      ..quadraticBezierTo(w * 0.34, h * 0.90, w * 0.22, h * 0.94)
      ..quadraticBezierTo(w * 0.10, h * 0.98, w * 0.06, h * 0.72)
      ..quadraticBezierTo(w * 0.02, h * 0.30, w * 0.22, h * 0.18)
      ..close();

    // توهج خلفي
    canvas.drawPath(
        body,
        Paint()
          ..color = C.electric.withOpacity(0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26));
    // جسم زجاجي
    canvas.drawPath(
        body,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x3DFFFFFF), Color(0x140A84FF), Color(0x0A64D2FF)],
          ).createShader(Offset.zero & size));
    // لمعة منسابة
    canvas.save();
    canvas.clipPath(body);
    final sx = -w * 0.4 + shine * w * 1.8;
    canvas.translate(sx, 0);
    canvas.rotate(-0.5);
    canvas.drawRect(
        Rect.fromLTWH(0, -h, w * 0.16, h * 3),
        Paint()
          ..shader = const LinearGradient(colors: [
            Color(0x00FFFFFF),
            Color(0x66FFFFFF),
            Color(0x00FFFFFF),
          ]).createShader(Rect.fromLTWH(0, 0, w * 0.16, h)));
    canvas.restore();
    // حافة لامعة
    canvas.drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xCCFFFFFF), Color(0x3364D2FF), Color(0x99FFFFFF)],
          ).createShader(Offset.zero & size));

    final ink = Paint()..color = C.text.withOpacity(0.92);
    // D-pad
    final dx = w * 0.30, dy = h * 0.44, arm = w * 0.028, len = w * 0.085;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(dx, dy), width: arm * 2, height: len * 2),
            const Radius.circular(4)),
        ink);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(dx, dy), width: len * 2, height: arm * 2),
            const Radius.circular(4)),
        ink);
    // أزرار يمين (معين)
    final bx = w * 0.72, by = h * 0.40, r = w * 0.030, gap = w * 0.075;
    final btnColors = [C.cyan, C.green, C.amber, C.red];
    final offs = [Offset(0, -gap), Offset(gap, 0), Offset(0, gap), Offset(-gap, 0)];
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(Offset(bx + offs[i].dx, by + offs[i].dy), r,
          Paint()..color = btnColors[i].withOpacity(0.9));
    }
    // عصيّتان
    for (final cx in [w * 0.42, w * 0.60]) {
      canvas.drawCircle(Offset(cx, h * 0.62), w * 0.052,
          Paint()..color = Colors.white.withOpacity(0.14));
      canvas.drawCircle(
          Offset(cx, h * 0.62),
          w * 0.052,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = Colors.white.withOpacity(0.55));
      canvas.drawCircle(Offset(cx - w * 0.014, h * 0.62 - w * 0.014), w * 0.016,
          Paint()..color = Colors.white.withOpacity(0.75));
    }
    // شريط نور علوي
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset(w * 0.5, h * 0.20), width: w * 0.20, height: 4),
            const Radius.circular(99)),
        Paint()..color = C.cyan.withOpacity(0.85));
    // نجوم صغيرة حول الدراع
    final star = Paint()..color = Colors.white.withOpacity(0.7);
    for (var i = 0; i < 10; i++) {
      final a = i * math.pi * 2 / 10 + shine * 0.6;
      canvas.drawCircle(
          Offset(w * 0.5 + math.cos(a) * w * 0.52,
              h * 0.48 + math.sin(a) * h * 0.55),
          1.4,
          star);
    }
  }

  @override
  bool shouldRepaint(_ControllerPainter old) => old.shine != shine;
}
