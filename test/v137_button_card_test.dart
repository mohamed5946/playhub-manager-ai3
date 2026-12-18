import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/theme.dart';
import 'package:playhub_manager/core/widgets.dart';

Widget wrap(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  group('توسيط نص الأزرار (سكرين شوت 18 ديسمبر)', () {
    for (final (name, btn) in <(String, Widget)>[
      ('عادي بأيقونة', PHButton('ابدأ جلسة', icon: Icons.play_arrow_rounded, onTap: () {})),
      ('كبير', PHButton('تسجيل الدخول', big: true, onTap: () {})),
      ('ممتد', SizedBox(width: 320, child: PHButton('سجّل الدراعات', expand: true, onTap: () {}))),
      ('soft', PHButton('العملاء', kind: BtnKind.soft, icon: Icons.groups_rounded, onTap: () {})),
    ]) {
      testWidgets('نص الزرار $name في النص عموديًا', (t) async {
        await t.pumpWidget(wrap(btn));
        final btnRect = t.getRect(find.byType(PHButton));
        final textRect = t.getRect(find.byType(Text).first);
        expect((textRect.center.dy - btnRect.center.dy).abs(), lessThan(2),
            reason: 'مركز النص ${textRect.center.dy} ومركز الزرار ${btnRect.center.dy}');
      });
    }
  });

  group('سطح الكارت الموحد الغامق', () {
    testWidgets('Glass بتدرج الكارت الموحد مهما كان tint/glow', (t) async {
      await t.pumpWidget(wrap(const Glass(
        tint: C.violet,
        glow: C.success,
        child: SizedBox(width: 120, height: 60),
      )));
      final containers = t.widgetList<Container>(find.byType(Container));
      final deco = containers
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.gradient is LinearGradient);
      final g = deco.gradient! as LinearGradient;
      expect(g.colors, [C.cardTop, C.cardBottom]);
      expect(deco.boxShadow!.length, 1, reason: 'لا توهج ملوّن حول الكارت');
    });

    testWidgets('StatTile بنفس سطح الكارت الموحد', (t) async {
      await t.pumpWidget(wrap(const SizedBox(
        width: 260,
        child: StatTile(label: 'صافي اليوم', icon: Icons.trending_up_rounded, color: C.violet, value: Text('0')),
      )));
      final containers = t.widgetList<Container>(find.byType(Container));
      final gradients = containers
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.gradient)
          .whereType<LinearGradient>()
          .map((g) => g.colors)
          .toList();
      expect(gradients, contains(equals([C.cardTop, C.cardBottom])));
    });
  });
}
