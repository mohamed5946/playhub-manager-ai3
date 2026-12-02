import 'package:flutter/material.dart';

import '../app_colors.dart';

/// شعار البرنامج: حبة زجاجية بزايا شفافة ولمسة Electric Blue.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AppLogoPainter(),
      ),
    );
  }
}

class _AppLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = size.width * 0.28;

    final surface = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: <Color>[AppColors.primary, AppColors.accent],
      ).createShader(rect);

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      surface,
    );

    final glow = Paint()
      ..color = AppColors.accent.withOpacity(0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(size.width * 0.06),
        Radius.circular(radius * 0.9),
      ),
      glow,
    );

    final play = Path();
    final center = size.width * 0.5;
    final half = size.width * 0.2;
    play.moveTo(center - half * 0.72, center - half);
    play.lineTo(center + half * 0.86, center);
    play.lineTo(center - half * 0.72, center + half);
    play.close();

    canvas.drawPath(play, Paint()..color = Colors.white.withOpacity(0.95));
  }

  @override
  bool shouldRepaint(covariant _AppLogoPainter oldDelegate) => false;
}
