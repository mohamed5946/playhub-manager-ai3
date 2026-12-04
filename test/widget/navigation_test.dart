import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/core/widgets/staggered_entrance.dart';
import 'package:playhub_manager/src/features/navigation/nav_destinations.dart';
import 'package:playhub_manager/src/features/navigation/side_nav_bar.dart';

void main() {
  testWidgets('القايمة الجانبية تعرض كل الوجهات وتنقل الاختيار',
      (tester) async {
    var selected = 0;
    var updatesOpened = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SideNavBar(
            destinations: const <NavDestination>[
              NavDestination(
                id: 'dashboard',
                icon: Icons.dashboard_outlined,
                label: 'لوحة التحكم',
              ),
              NavDestination(
                id: 'partitions',
                icon: Icons.sports_esports_outlined,
                label: 'الأجهزة',
              ),
              NavDestination(
                id: 'settings',
                icon: Icons.tune,
                label: 'الإعدادات',
              ),
            ],
            currentIndex: selected,
            onSelect: (index) => selected = index,
            onOpenUpdates: () => updatesOpened = true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('لوحة التحكم'), findsOneWidget);
    expect(find.text('الأجهزة'), findsOneWidget);
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('التحديثات'), findsOneWidget);

    await tester.tap(find.text('الأجهزة'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(selected, 1);

    await tester.tap(find.text('التحديثات'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(updatesOpened, isTrue);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('قائمة الوجهات تشمل الشاشات الاثنتي عشرة بالترتيب المعتمد',
      (tester) async {
    expect(navDestinations.length, 12);
    expect(
      navDestinations.map((item) => item.id).toList(),
      <String>[
        'dashboard',
        'partitions',
        'sessions',
        'invoices',
        'products',
        'tournaments',
        'reports',
        'records',
        'settings',
        'about',
        'devtools',
        'customers',
      ],
    );
    expect(
      navDestinations
          .firstWhere((item) => item.id == 'settings')
          .ownerOnly,
      isTrue,
    );
    expect(
      navDestinations
          .firstWhere((item) => item.id == 'customers')
          .ownerOnly,
      isTrue,
    );
    expect(navDestinations.last.id, 'customers');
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
