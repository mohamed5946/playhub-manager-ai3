import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/features/dashboard/welcome_hero_card.dart';

void main() {
  testWidgets('بطاقة الترحيب مدمجة ولا يقصّ منها نص أو زر', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          // Align يرخي قيود الشاشة المشدودة حتى يأخذ SizedBox عرضه.
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 1056,
              child: WelcomeHeroCard(
                userName: 'محمد',
                roleLabel: 'المالك',
                dateText: 'الجمعة 4 ديسمبر 2026',
                onShowDevices: _noop,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final heroRect = tester.getRect(find.byType(WelcomeHeroCard));
    // نحو خُمس العرض: 200–240px عند 1280px.
    expect(heroRect.height, greaterThanOrEqualTo(200));
    expect(heroRect.height, lessThanOrEqualTo(240));
    final buttonRect = tester.getRect(find.text('عرض الأجهزة'));
    expect(heroRect.contains(buttonRect.topLeft), isTrue);
    expect(heroRect.contains(buttonRect.bottomRight), isTrue);
    expect(find.text('مرحباً بك في PlayHub Manager'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('بطاقة الترحيب لا تفيض مع تكبير الخط 1.3', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          // Align يرخي قيود الشاشة المشدودة حتى يأخذ SizedBox عرضه.
          child: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 1056,
              child: WelcomeHeroCard(
                userName: 'محمد',
                roleLabel: 'المالك',
                dateText: 'الجمعة 4 ديسمبر 2026',
                onShowDevices: _noop,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final heroRect = tester.getRect(find.byType(WelcomeHeroCard));
    final buttonRect = tester.getRect(find.text('عرض الأجهزة'));
    expect(heroRect.contains(buttonRect.topLeft), isTrue);
    expect(heroRect.contains(buttonRect.bottomRight), isTrue);
    expect(find.text('مرحباً بك في PlayHub Manager'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
