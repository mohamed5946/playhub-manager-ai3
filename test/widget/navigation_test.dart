import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/core/widgets/floating_nav_bar.dart';
import 'package:playhub_manager/src/core/widgets/staggered_entrance.dart';

void main() {
  testWidgets('شريط التنقل يعرض كل العناصر وينقل الاختيار', (tester) async {
    var selected = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FloatingNavBar(
            items: const <NavItem>[
              NavItem(icon: Icons.dashboard_outlined, label: 'لوحة التحكم'),
              NavItem(icon: Icons.sports_esports_outlined, label: 'الأجهزة'),
            ],
            currentIndex: selected,
            onTap: (index) => selected = index,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('لوحة التحكم'), findsOneWidget);
    expect(find.text('الأجهزة'), findsOneWidget);

    await tester.tap(find.text('الأجهزة'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(selected, 1);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('الحركة المتدرجة تُظهر العنصر بعد انتهائها', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: StaggeredEntrance(
            index: 0,
            child: Text('عنصر القائمة'),
          ),
        ),
      ),
    );

    expect(find.text('عنصر القائمة'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 700));
    final fade = tester.widget<FadeTransition>(
      find.ancestor(
        of: find.text('عنصر القائمة'),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, 1.0);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('العناصر المتدرجة تظهر بتتابع زمني مختلف', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              StaggeredEntrance(index: 0, child: Text('الأول')),
              StaggeredEntrance(index: 3, child: Text('الرابع')),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 60));

    final fades = tester
        .widgetList<FadeTransition>(
          find.byType(FadeTransition),
        )
        .toList();
    expect(fades.length, 2);
    expect(fades[0].opacity.value, greaterThan(fades[1].opacity.value));

    await tester.pumpWidget(const SizedBox());
  });
}
