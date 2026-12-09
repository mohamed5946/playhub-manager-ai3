import 'package:flutter/material.dart';
import '../../core/anim.dart';
import '../../core/open_url.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../services/update_service.dart';

/// صفحة «عن التطبيق»: الشعار والاسم والإصدار وبيانات المطوّر.
/// مفتوحة لكل الموظفين (بدون بوابة أدمن) — مثل صفحة معلومات البرنامج في الإصدار القديم.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _portfolio = 'https://mohamed5946.github.io/portfolio/';

  @override
  Widget build(BuildContext context) {
    return ScreenPad(
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PageHeader('عن التطبيق', subtitle: 'معلومات البرنامج والمطوّر'),
          Staggered(
            index: 0,
            child: Glass(
              glow: C.cyan,
              padding: const EdgeInsets.all(32),
              child: Column(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: Image.asset('assets/icon/playhub_icon.png', width: 110, height: 110, fit: BoxFit.cover),
                ),
                const SizedBox(height: 20),
                Text('PlayHub Manager', style: T.h1),
                const SizedBox(height: 6),
                Text('نظام إدارة محلات الألعاب والـ Gaming Café', style: T.bodyDim, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                StatusPill('الإصدار v$kAppVersion', C.cyan, icon: Icons.verified_rounded),
                const SizedBox(height: 28),
                const Divider(color: C.line),
                const SizedBox(height: 20),
                Row(children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(shape: BoxShape.circle, gradient: C.brand),
                    alignment: Alignment.center,
                    child: Text('M', style: T.h2.copyWith(color: const Color(0xFF021226))),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('المطوّر', style: T.label),
                      const SizedBox(height: 2),
                      Text('Mohamed El Sayed', style: T.h3),
                    ]),
                  ),
                ]),
                const SizedBox(height: 24),
                PHButton('تواصل مع المطور', icon: Icons.open_in_new_rounded, big: true, expand: true, onTap: () async {
                  try {
                    await openUrl(_portfolio);
                  } catch (_) {
                    if (context.mounted) toast(context, 'تعذر فتح المتصفح', error: true);
                  }
                }),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
