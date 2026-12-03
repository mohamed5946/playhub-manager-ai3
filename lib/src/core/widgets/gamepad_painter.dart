import 'package:flutter/material.dart';

/// يرسم يد تحكم (Gamepad) بأسلوب النيون — جسم داكن متدرّج
/// مع توهّج سماوي وأزرار بألوان بلايستيشن.
/// يُستخدم على صفحة الدخول وفي بطاقة الترحيب.
///
/// الرسم نسبي لحجم الـ CustomPaint: العرض W والارتفاع ≈ 0.62 × W.
class GamepadPainter extends CustomPainter {
  const GamepadPainter({
    this.glowColor = const Color(0xFF55C8D9),
    this.glowStrength = 0.55,
  });

  final Color glowColor;
  final double glowStrength;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bodyGradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: <Color>[
        const Color(0xFF2A3F6B),
        const Color(0xFF16233F),
        const Color(0xFF0D1730),
      ],
    );

    // التوهّج تحت الجسم.
    final glowPaint = Paint()
      ..color = glowColor.withOpacity(0.35 * glowStrength)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.62),
        width: w * 0.92,
        height: h * 0.55,
      ),
      glowPaint,
    );

    // المقبضان — مستطيلان مدوّران مائلان للأسفل.
    final handlePaint = Paint()
      ..shader = bodyGradient.createShader(
        Rect.fromLTWH(0, 0, w, h),
      );
    canvas.save();
    canvas.translate(w * 0.16, h * 0.44);
    canvas.rotate(0.42);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-w * 0.075, -h * 0.10, w * 0.15, h * 0.34),
        Radius.circular(w * 0.07),
      ),
      handlePaint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(w * 0.84, h * 0.44);
    canvas.rotate(-0.42);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-w * 0.075, -h * 0.10, w * 0.15, h * 0.34),
        Radius.circular(w * 0.07),
      ),
      handlePaint,
    );
    canvas.restore();

    // الجسم الرئيسي.
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.05, h * 0.06, w * 0.90, h * 0.52),
      Radius.circular(w * 0.16),
    );
    canvas.drawRRect(
      bodyRect,
      Paint()..shader = bodyGradient.createShader(bodyRect.outerRect),
    );
    // حافة علوية مضيئة.
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = glowColor.withOpacity(0.65),
    );

    // زرارا الكتف.
    final shoulderPaint = Paint()..color = const Color(0xFF3A548C);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.16, h * 0.015, w * 0.20, h * 0.07),
        Radius.circular(h * 0.035),
      ),
      shoulderPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.64, h * 0.015, w * 0.20, h * 0.07),
        Radius.circular(h * 0.035),
      ),
      shoulderPaint,
    );

    // لوحة اللمس.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.42, h * 0.14, w * 0.16, h * 0.13),
        Radius.circular(w * 0.02),
      ),
      Paint()..color = const Color(0xFF101E3A),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.42, h * 0.14, w * 0.16, h * 0.13),
        Radius.circular(w * 0.02),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF2E4A7A),
    );

    // أسهم الاتجاهات (D-pad) — يسار.
    _drawDPad(canvas, Offset(w * 0.185, h * 0.30), w * 0.052);

    // أزرار الأكشن — يمين (مثلث/دائرة/إكس/مربع بألوان بلايستيشن).
    _drawActionButtons(canvas, Offset(w * 0.815, h * 0.30), w * 0.030);

    // العصا التناظرية — دائرتان سفليتان.
    _drawStick(canvas, Offset(w * 0.36, h * 0.44), w * 0.075);
    _drawStick(canvas, Offset(w * 0.64, h * 0.44), w * 0.075);

    // زر PS.
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.40),
      w * 0.022,
      Paint()..color = const Color(0xFF4C83F6),
    );
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.40),
      w * 0.022,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withOpacity(0.55),
    );
  }

  void _drawDPad(Canvas canvas, Offset center, double arm) {
    final paint = Paint()..color = const Color(0xFF1A2B4D);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFF3A548C);
    final horizontal = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: arm * 2.6,
        height: arm * 0.95,
      ),
      Radius.circular(arm * 0.3),
    );
    final vertical = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: center,
        width: arm * 0.95,
        height: arm * 2.6,
      ),
      Radius.circular(arm * 0.3),
    );
    canvas.drawRRect(horizontal, paint);
    canvas.drawRRect(vertical, paint);
    canvas.drawRRect(horizontal, stroke);
    canvas.drawRRect(vertical, stroke);
  }

  void _drawActionButtons(Canvas canvas, Offset center, double r) {
    const colors = <Color>[
      Color(0xFF22C55E), // مثلث — أعلى
      Color(0xFFEF4444), // دائرة — يمين
      Color(0xFF4C83F6), // إكس — أسفل
      Color(0xFFEC4899), // مربع — يسار
    ];
    final offsets = <Offset>[
      Offset(0, -r * 1.55),
      Offset(r * 1.55, 0),
      Offset(0, r * 1.55),
      Offset(-r * 1.55, 0),
    ];
    for (var i = 0; i < 4; i++) {
      final position = center + offsets[i];
      canvas.drawCircle(
        position,
        r,
        Paint()..color = colors[i],
      );
      canvas.drawCircle(
        position,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withOpacity(0.5),
      );
    }
  }

  void _drawStick(Canvas canvas, Offset center, double r) {
    // قاعدة دائرية غائرة.
    canvas.drawCircle(
      center,
      r * 1.15,
      Paint()..color = const Color(0xFF0A1428),
    );
    // جسم العصا.
    canvas.drawCircle(
      center,
      r,
      Paint()..color = const Color(0xFF2A3F6B),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF4C83F6).withOpacity(0.7),
    );
    // سطح العصا.
    canvas.drawCircle(
      center,
      r * 0.55,
      Paint()..color = const Color(0xFF3A548C),
    );
  }

  @override
  bool shouldRepaint(covariant GamepadPainter oldDelegate) =>
      oldDelegate.glowColor != glowColor ||
      oldDelegate.glowStrength != glowStrength;
}

/// رسم مبسّط لوحدة تحكم ألعاب (كونسول) — صندوق عمودي
/// بخط نيون مضيء وفتحة قرص. يُستخدم بجانب اليد في بطاقة الترحيب.
class ConsolePainter extends CustomPainter {
  const ConsolePainter({this.glowColor = const Color(0xFF4C83F6)});

  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.18, h * 0.04, w * 0.64, h * 0.92),
      Radius.circular(w * 0.10),
    );

    // التوهّج.
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..color = glowColor.withOpacity(0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // الجسم.
    final gradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[
        const Color(0xFF2A3F6B),
        const Color(0xFF0D1730),
      ],
    );
    canvas.drawRRect(
      bodyRect,
      Paint()..shader = gradient.createShader(bodyRect.outerRect),
    );
    canvas.drawRRect(
      bodyRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = glowColor.withOpacity(0.7),
    );

    // خط النيون العمودي.
    final stripePaint = Paint()
      ..color = glowColor
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.5),
          width: w * 0.05,
          height: h * 0.62,
        ),
        Radius.circular(w * 0.025),
      ),
      stripePaint,
    );

    // فتحة القرص.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.30, h * 0.16, w * 0.40, h * 0.045),
        Radius.circular(h * 0.02),
      ),
      Paint()..color = const Color(0xFF0A1428),
    );

    // زر التشغيل.
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.82),
      w * 0.05,
      Paint()..color = glowColor,
    );
  }

  @override
  bool shouldRepaint(covariant ConsolePainter oldDelegate) =>
      oldDelegate.glowColor != glowColor;
}

/// طفو لطيف مستمر — يحرّك الابن لأعلى ولأسفل بسلاسة.
/// متحكم واحد + منحنى واحد، بلا أي قفزات.
class FloatingWidget extends StatefulWidget {
  const FloatingWidget({
    super.key,
    required this.child,
    this.amplitude = 10,
    this.duration = const Duration(milliseconds: 2600),
  });

  final Widget child;

  /// أقصى إزاحة بالبكسل لأعلى ولأسفل.
  final double amplitude;
  final Duration duration;

  @override
  State<FloatingWidget> createState() => _FloatingWidgetState();
}

class _FloatingWidgetState extends State<FloatingWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _offset;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
    )..repeat(reverse: true);
    _offset = Tween<double>(
      begin: -widget.amplitude,
      end: widget.amplitude,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _offset,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _offset.value),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// قوس قزح خفيف: نصف دائرة متوهجة تحت اليد — "المنصة المضيئة".
class GlowPlatform extends StatelessWidget {
  const GlowPlatform({super.key, this.width = 300, this.height = 90});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(width, height),
      painter: _GlowPlatformPainter(),
    );
  }
}

class _GlowPlatformPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.55);
    final gradient = RadialGradient(
      colors: <Color>[
        const Color(0xFF4C83F6).withOpacity(0.55),
        const Color(0xFF55C8D9).withOpacity(0.28),
        Colors.transparent,
      ],
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: size.width,
        height: size.height,
      ),
      Paint()..shader = gradient.createShader(
        Rect.fromCenter(
          center: center,
          width: size.width,
          height: size.height,
        ),
      ),
    );
    // حلقة مضيئة.
    canvas.drawOval(
      Rect.fromCenter(
        center: center,
        width: size.width * 0.82,
        height: size.height * 0.62,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF55C8D9).withOpacity(0.8)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
