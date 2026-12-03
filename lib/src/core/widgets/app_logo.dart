import 'package:flutter/material.dart';

/// شعار البرنامج الحقيقي — علامة PlayStation من ملف اللوجو المعتمد
/// (خلفية بيضاء أُزيلت إلى شفافية)، لا رسم.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        'assets/images/ps_mark.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
      ),
    );
  }
}
