import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_colors.dart';

/// شعار البرنامج: دراع نيون مضيء أخضر (Apple systemGreen #30D158) —
/// مرسوم بالكود، دراع فقط، بلا مربع أو إطار أو نص داخله.
/// اختاره محمد: «دراع النيون المضيء».
class NeonGamepadPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 120, size.height / 80);
    canvas.save();
    canvas.translate(
      (size.width - 120 * scale) / 2,
      (size.height - 80 * scale) / 2,
    );
    canvas.scale(scale);

    const green = AppColors.accent;

    // --- جسم الدراع -------------------------------------------------------
    final body = Path()
      ..moveTo(28, 20)
      ..cubicTo(18, 20, 11, 29, 12, 41)
      ..cubicTo(13, 53, 18, 61, 27, 59)
      ..cubicTo(33, 57, 37, 51, 41, 47)
      ..lineTo(79, 47)
      ..cubicTo(83, 51, 87, 57, 93, 59)
      ..cubicTo(102, 61, 107, 53, 108, 41)
      ..cubicTo(109, 29, 102, 20, 92, 20)
      ..cubicTo(72, 15, 48, 15, 28, 20)
      ..close();

    // تعبئة خافتة حتى يقرأ الشكل كدراع مصمت.
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(12, 0),
          const Offset(108, 0),
          [green.withOpacity(0.10), green.withOpacity(0.06)],
        ),
    );
    // تمريرات توهج، ثم الخط الأساسي المضيء.
    for (final (width, color) in <(double, Color)>[
      (9.0, green.withOpacity(0.12)),
      (5.0, green.withOpacity(0.28)),
    ]) {
      canvas.drawPath(
        body,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.drawPath(
      body,
      Paint()
        ..color = green
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    // خط أبيض ساخن فوق الخط الأخضر.
    canvas.drawPath(
      body,
      Paint()
        ..color = Colors.white.withOpacity(0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    void neonShape(Path p, Color core) {
      canvas.drawPath(
        p,
        Paint()
          ..color = core.withOpacity(0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawPath(p, Paint()..color = core);
    }

    void neonCircle(Offset c, double r, Color core) {
      canvas.drawCircle(
        c,
        r + 2.5,
        Paint()..color = core.withOpacity(0.30),
      );
      canvas.drawCircle(c, r, Paint()..color = core);
    }

    // الأسهم (يسار).
    final dpad = Path()
      ..addRRect(RRect.fromLTRBR(27, 31, 45, 37, const Radius.circular(2.5)))
      ..addRRect(RRect.fromLTRBR(33, 25, 39, 43, const Radius.circular(2.5)));
    neonShape(dpad, green);

    // أزرار الأكشن (يمين).
    for (final c in <Offset>[
      const Offset(84, 27),
      const Offset(91, 34),
      const Offset(84, 41),
      const Offset(77, 34),
    ]) {
      neonCircle(c, 3.4, green);
    }

    // العصا (أسفل المنتصف).
    neonCircle(const Offset(52, 41), 3.8, green);
    neonCircle(const Offset(68, 41), 3.8, green);

    // زرا البدء/الاختيار (أعلى المنتصف).
    neonShape(
      Path()
        ..addRRect(RRect.fromLTRBR(55, 24, 60, 26.5, const Radius.circular(1.2)))
        ..addRRect(RRect.fromLTRBR(62, 24, 67, 26.5, const Radius.circular(1.2))),
      Colors.white,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// شعار البرنامج: الدراع وحده — بلا حاوية أو إطار أو نص.
class AppLogo extends StatelessWidget {
  /// عرض الدراع؛ الارتفاع يتبع النسبة 120:80.
  const AppLogo({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.68,
      child: CustomPaint(
        painter: NeonGamepadPainter(),
      ),
    );
  }
}
