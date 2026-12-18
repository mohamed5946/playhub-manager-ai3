import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme.dart';

/// مشهد صفحة الدخول المعتمدة (18 ديسمبر 2026): خلفية متحركة خفيفة
/// مرسومة بعناصر محدودة داخل RepaintBoundary واحد، وستة لعيبة
/// منفصلين مندمجين في الخلفية، ودراع DualSense بعينين على التاتش باد.
class LoginPlayer {
  final String keyName;
  final String asset;
  final bool left;
  final int row; // 0 فوق، 1 وسط، 2 تحت
  final double depth;
  const LoginPlayer(this.keyName, this.asset, this.left, this.row, this.depth);
}

const kLoginPlayers = <LoginPlayer>[
  LoginPlayer('aboutrika', 'assets/images/login/aboutrika.webp', true, 0, .55),
  LoginPlayer('salah', 'assets/images/login/salah.webp', true, 1, .8),
  LoginPlayer('messi', 'assets/images/login/messi.webp', true, 2, 1.05),
  LoginPlayer('marcelo', 'assets/images/login/marcelo.webp', false, 0, .55),
  LoginPlayer('ozil', 'assets/images/login/ozil.webp', false, 1, .8),
  LoginPlayer('ronaldo', 'assets/images/login/ronaldo.webp', false, 2, 1.05),
];

/// وجهة طيران كل لاعب عند نجاح الدخول (500ms، كلهم في نفس الوقت):
/// فوق للزاوية العلوية، وسط للجنب، تحت للزاوية السفلية — كلٌّ لجهته.
Offset loginPlayerFlyOffset(LoginPlayer p, Size size) {
  final dx = (p.left ? -1 : 1) * size.width * .62;
  final dy = switch (p.row) {
    0 => -size.height * .62,
    2 => size.height * .62,
    _ => 0.0,
  };
  return Offset(dx, dy);
}

/// عرض اللاعب الأساسي زي المعاينة المعتمدة: min(27vw, 30vh, 400).
double loginPlayerBaseWidth(Size size) =>
    math.min(size.width * .27, math.min(size.height * .30, 400));

/// موضع اللاعب زي المعاينة: العمودان حوالين الكارت مباشرة (الحافة
/// الداخلية عند مركز الشاشة ±198 في الشاشات الواسعة)، والصفوف
/// متداخلة، واللي في النص مزاح لبره سنة. لا تطرف على الأطراف.
Rect loginPlayerRect(LoginPlayer p, Size size) {
  final pw = loginPlayerBaseWidth(size);
  final scale = switch (p.row) { 0 => .95, 1 => 1.02, _ => 1.12 };
  final w = pw * scale;
  final h = w * 50 / 39;
  final step = pw * .862;
  final totalH = step * 2 + pw * 1.12 * 50 / 39;
  final top = size.height / 2 - totalH / 2 + step * p.row;
  final anchor = math.min(198.0, size.width * .30);
  final outward = p.row == 1 ? pw * .14 : 0.0;
  final left = p.left
      ? size.width / 2 - anchor - w - outward
      : size.width / 2 + anchor + outward;
  return Rect.fromLTWH(left, top, w, h);
}

/// بهتان خفيف يخلي اللعيبة جزء من الصفحة وملامحهم باينة.
double loginPlayerOpacity(LoginPlayer p, double mood) =>
    ((switch (p.row) { 0 => .84, 1 => .88, _ => .92 }) + mood * .06)
        .clamp(0.0, 1.0);

class LoginSceneBackground extends StatelessWidget {
  final double phase; // 0..1 تتكرر ببطء
  final Offset mouse; // -1..1
  final double errorGlow; // 0..1 احمرار الغلط
  final double successGlow; // 0..1 خضار الصح
  const LoginSceneBackground({
    super.key,
    required this.phase,
    required this.mouse,
    this.errorGlow = 0,
    this.successGlow = 0,
  });

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: _ScenePainter(phase, mouse, errorGlow, successGlow),
          size: Size.infinite,
        ),
      );
}

class _ScenePainter extends CustomPainter {
  final double phase;
  final Offset mouse;
  final double errorGlow;
  final double successGlow;
  const _ScenePainter(this.phase, this.mouse, this.errorGlow, this.successGlow);

  static final _rnd = math.Random(137);
  static final _stars =
      List.generate(54, (_) => Offset(_rnd.nextDouble(), _rnd.nextDouble()));
  static final _shapes = List.generate(
      14,
      (i) => (
            x: _rnd.nextDouble(),
            y: _rnd.nextDouble() * .85,
            s: 10 + _rnd.nextDouble() * 34,
            kind: i % 4,
            drift: _rnd.nextDouble(),
          ));

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF07142E), Color(0xFF02040A)],
          ).createShader(rect));

    // سُدم ملونة بتتنفس — ثلاث هالات بس حفاظًا على الأداء.
    final breathe = .5 + .5 * math.sin(phase * math.pi * 2);
    void nebula(Offset c, double r, Color color, double a) {
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = RadialGradient(
                    colors: [color.withOpacity(a), color.withOpacity(0)])
                .createShader(Rect.fromCircle(center: c, radius: r)));
    }

    nebula(Offset(size.width * (.22 + mouse.dx * .01), size.height * .2),
        size.width * .42, C.primary, .20 + breathe * .05);
    nebula(Offset(size.width * .82, size.height * .3), size.width * .36,
        const Color(0xFFBF5AF2), .12 + breathe * .04);
    nebula(Offset(size.width * .5, size.height * .95), size.width * .5,
        C.primarySoft, .12);

    // نجوم محدودة بتلمع.
    final starPaint = Paint()..color = Colors.white;
    for (var i = 0; i < _stars.length; i++) {
      final s = _stars[i];
      final tw = .35 + .65 * (.5 + .5 * math.sin(phase * math.pi * 2 + i));
      starPaint.color = Colors.white.withOpacity(.25 + tw * .55);
      canvas.drawCircle(
          Offset(s.dx * size.width + mouse.dx * 4 * (i % 3),
              s.dy * size.height + mouse.dy * 3 * (i % 2)),
          i % 9 == 0 ? 1.8 : 1.1,
          starPaint);
    }

    // أشكال PlayStation عايمة △ ○ ✕ □ بهالة خفيفة وخطوط كوكبة.
    const colors = [C.success, C.danger, C.primary, Color(0xFFBF5AF2)];
    final pts = <Offset>[];
    for (final sh in _shapes) {
      final bob = math.sin(phase * math.pi * 2 + sh.drift * 6) * 7;
      final c = Offset(sh.x * size.width + mouse.dx * 8 * sh.drift,
          sh.y * size.height + bob);
      pts.add(c);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = colors[sh.kind].withOpacity(.38);
      final s = sh.s;
      switch (sh.kind) {
        case 0:
          canvas.drawPath(
              Path()
                ..moveTo(c.dx, c.dy - s / 2)
                ..lineTo(c.dx + s / 2, c.dy + s / 2)
                ..lineTo(c.dx - s / 2, c.dy + s / 2)
                ..close(),
              paint);
        case 1:
          canvas.drawCircle(c, s / 2, paint);
        case 2:
          canvas.drawLine(
              c + Offset(-s / 2, -s / 2), c + Offset(s / 2, s / 2), paint);
          canvas.drawLine(
              c + Offset(s / 2, -s / 2), c + Offset(-s / 2, s / 2), paint);
        default:
          canvas.drawRect(
              Rect.fromCenter(center: c, width: s, height: s), paint);
      }
    }
    final link = Paint()
      ..color = C.primarySoft.withOpacity(.10)
      ..strokeWidth = 1;
    for (var i = 0; i + 1 < pts.length; i += 3) {
      if ((pts[i] - pts[i + 1]).distance < size.width * .3) {
        canvas.drawLine(pts[i], pts[i + 1], link);
      }
    }

    // أرضية شبكية بمنظور بتتحرك لتحت ببطء.
    final horizon = size.height * .82;
    final grid = Paint()
      ..color = C.primary.withOpacity(.16)
      ..strokeWidth = 1;
    for (var i = -8; i <= 8; i++) {
      canvas.drawLine(Offset(size.width / 2 + i * size.width * .035, horizon),
          Offset(size.width / 2 + i * size.width * .16, size.height), grid);
    }
    for (var i = 0; i < 7; i++) {
      final t = ((i + phase) % 7) / 7;
      final y = horizon + (size.height - horizon) * t * t;
      canvas.drawLine(Offset(0, y), Offset(size.width, y),
          Paint()..color = C.primary.withOpacity(.05 + t * .14));
    }

    // شهاب واحد بيعدي كل دورة.
    final mx = size.width * (1.1 - phase * 1.3);
    final my = size.height * (.08 + phase * .22);
    canvas.drawLine(
        Offset(mx, my),
        Offset(mx + 90, my - 34),
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.white.withOpacity(.75),
            Colors.white.withOpacity(0)
          ]).createShader(
              Rect.fromPoints(Offset(mx, my), Offset(mx + 90, my - 34)))
          ..strokeWidth = 2);

    if (errorGlow > 0) {
      canvas.drawRect(
          rect, Paint()..color = C.danger.withOpacity(.30 * errorGlow));
    }
    if (successGlow > 0) {
      canvas.drawRect(
          rect, Paint()..color = C.success.withOpacity(.26 * successGlow));
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.phase != phase ||
      old.mouse != mouse ||
      old.errorGlow != errorGlow ||
      old.successGlow != successGlow;
}

/// اللعيبة الستة: كل واحد صورة لوحده بيتحرك لوحده، وبيطير لجهته
/// عند نجاح الدخول. الصور شفافة الخلفية فمندمجين في خلفية الموقع.
class LoginPlayers extends StatelessWidget {
  final double phase;
  final Offset mouse;
  final double fly; // 0 ثابت، 1 طار لزاويته
  final double mood; // -1 غلط يبهت، +1 صح ينوّر
  const LoginPlayers({
    super.key,
    required this.phase,
    required this.mouse,
    required this.fly,
    this.mood = 0,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      return Stack(children: [
        for (final p in kLoginPlayers) _player(p, size),
      ]);
    });
  }

  Widget _player(LoginPlayer p, Size size) {
    final rect = loginPlayerRect(p, size);
    final bob =
        math.sin(phase * math.pi * 2 + p.row * 1.7 + (p.left ? 0 : 2.4)) * 5;
    final flyOffset =
        loginPlayerFlyOffset(p, size) * Curves.easeInCubic.transform(fly);
    final parallax = Offset(mouse.dx * 8 * p.depth, mouse.dy * 5 * p.depth);
    final opacity = loginPlayerOpacity(p, mood) * (1 - fly * .25);
    final tint = p.left ? C.primarySoft : const Color(0xFFFF5A4E);
    return Positioned(
      left: rect.left + parallax.dx + flyOffset.dx,
      top: rect.top + bob + parallax.dy + flyOffset.dy,
      width: rect.width,
      height: rect.height,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: Stack(children: [
            // نور دافي منتشر ورا اللاعب يذوبه في الخلفية من غير
            // هالة سودا ولا بلور مكلف.
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -.1),
                    radius: .72,
                    colors: [
                      const Color(0xFFFFD682).withOpacity(.13 * opacity),
                      tint.withOpacity(.07 * opacity),
                      Colors.transparent,
                    ],
                    stops: const [0, .55, 1],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Image.asset(
                p.asset,
                key: Key('login-player-${p.keyName}'),
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                cacheWidth: (rect.width * 1.6).round(),
                filterQuality: FilterQuality.medium,
                // ألفا الصورة نفسها بدل Opacity حتى لا تُبنى طبقة
                // حفظ منفصلة لكل لاعب في كل إطار.
                color: Color.fromRGBO(255, 255, 255, opacity),
                colorBlendMode: BlendMode.modulate,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// الدراع الواقعي (75% من حجم المعاينة الأول) بعينين على التاتش باد
/// بتتابع الماوس وبتغمض أثناء كتابة كلمة المرور.
class LoginController extends StatelessWidget {
  final double width;
  final Offset mouse; // -1..1
  final bool eyesClosed;
  final double mood; // -1 أحمر، +1 أخضر
  const LoginController({
    super.key,
    required this.width,
    required this.mouse,
    required this.eyesClosed,
    this.mood = 0,
  });

  @override
  Widget build(BuildContext context) {
    final h = width * .6625;
    final eyeW = width * .052;
    final eyeH = eyeW * 1.25;
    Widget eye(double cx) => Positioned(
          left: width * cx - eyeW / 2,
          top: h * .265 - eyeH / 2,
          width: eyeW,
          height: eyeH,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: eyesClosed ? .08 : 1.0),
            duration: const Duration(milliseconds: 160),
            builder: (_, sy, child) =>
                Transform.scale(scaleY: sy, child: child),
            child: Container(
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: Align(
                alignment: Alignment(mouse.dx * .55, mouse.dy * .55),
                child: Container(
                  width: eyeW * .42,
                  height: eyeW * .42,
                  decoration: const BoxDecoration(
                      color: Color(0xFF0A0F1E), shape: BoxShape.circle),
                ),
              ),
            ),
          ),
        );
    final strip = mood < 0
        ? C.danger
        : mood > 0
            ? C.success
            : C.primary;
    return SizedBox(
      width: width,
      height: h,
      child: Stack(children: [
        Positioned.fill(
          child: Image.asset('assets/images/login/dualsense.webp',
              key: const Key('login-controller'),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium),
        ),
        // شرايط نور الدراع: تحمر مع الغلط وتخضر مع الصح.
        for (final x in [.325, .662])
          Positioned(
            left: width * x,
            top: h * .06,
            width: width * .012,
            height: h * .34,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: strip.withOpacity(.85),
                borderRadius: BorderRadius.circular(99),
                boxShadow: [
                  BoxShadow(color: strip.withOpacity(.8), blurRadius: 12)
                ],
              ),
            ),
          ),
        eye(.462),
        eye(.538),
      ]),
    );
  }
}

/// قوة كلمة المرور 0..4 ودرجتها بالعربي.
(int, String) passwordStrength(String v) {
  if (v.isEmpty) return (0, 'لسه ما كتبتش');
  var score = 0;
  if (v.length >= 6) score++;
  if (v.length >= 10) score++;
  if (RegExp(r'[0-9]').hasMatch(v) && RegExp(r'[A-Za-z]').hasMatch(v)) score++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(v) ||
      (RegExp(r'[A-Z]').hasMatch(v) && RegExp(r'[a-z]').hasMatch(v))) {
    score++;
  }
  score = score.clamp(1, 4);
  return (
    score,
    switch (score) {
      1 => 'ضعيفة',
      2 => 'متوسطة',
      3 => 'كويسة',
      _ => 'قوية جدًا',
    }
  );
}
