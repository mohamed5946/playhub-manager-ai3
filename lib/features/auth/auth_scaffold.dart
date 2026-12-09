import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/anim.dart';
import '../../core/theme.dart';

/// هيكل شاشات الدخول والإعداد: شعار متوهّج + بطاقة زجاجية في المنتصف
class AuthScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget child;
  final double width;
  const AuthScaffold({super.key, required this.title, required this.subtitle, required this.child, this.width = 460});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AuroraBackground(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Staggered(
              index: 0,
              from: const Offset(0, 30),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const _Logo(),
                  const SizedBox(height: 22),
                  Text('PlayHub', style: T.display.copyWith(letterSpacing: -.5)),
                  const SizedBox(height: 4),
                  Text('Manager', style: T.h3.copyWith(color: C.cyan, letterSpacing: 6, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 30),
                  Glass(
                    blur: true,
                    radius: R.xl,
                    padding: const EdgeInsets.fromLTRB(32, 30, 32, 32),
                    glow: C.blue,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text(title, style: T.h2, textAlign: TextAlign.center),
                      const SizedBox(height: 6),
                      Text(subtitle, style: T.small, textAlign: TextAlign.center),
                      const SizedBox(height: 26),
                      child,
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();
  @override
  Widget build(BuildContext context) {
    return Pulse(
      child: Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: C.brand,
          boxShadow: [
            BoxShadow(color: C.cyan.withOpacity(.45), blurRadius: 44, spreadRadius: -4),
            BoxShadow(color: C.blue.withOpacity(.5), blurRadius: 70, spreadRadius: -10, offset: const Offset(0, 20)),
          ],
        ),
        child: Container(
          margin: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(27),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.white.withOpacity(.28), Colors.white.withOpacity(0)],
            ),
          ),
          child: const Icon(Icons.sports_esports_rounded, size: 50, color: Color(0xFF021226)),
        ),
      ),
    );
  }
}

/// اهتزاز أفقي عند الخطأ
class Shake extends StatefulWidget {
  final Widget child;
  final int trigger; // يتغير الرقم لتشغيل الاهتزاز
  const Shake({super.key, required this.child, required this.trigger});
  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  @override
  void didUpdateWidget(covariant Shake old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) => Transform.translate(
          offset: Offset(math.sin(_c.value * math.pi * 6) * 10 * (1 - _c.value), 0),
          child: child,
        ),
      );
}
