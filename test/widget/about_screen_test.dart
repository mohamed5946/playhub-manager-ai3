import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/features/about/about_screen.dart';
import 'package:playhub_manager/src/features/navigation/nav_destinations.dart';

void main() {
  testWidgets('صفحة حول البرنامج تعرض معلومات البرنامج ونص SQLite',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AboutScreen()),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('PlayHub Manager'), findsOneWidget);
    expect(find.text('الإصدار 1.0.6.1'), findsOneWidget);
    expect(
      find.text(
        'كل البيانات محفوظة في ملف SQLite واحد على جهاز المحل، ولا يحتاج البرنامج إنترنت في أي خطوة.',
      ),
      findsOneWidget,
    );
    expect(find.text('اتصال بالمطور'), findsOneWidget);
    expect(find.text('Mohamed El Sayed'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('زر اتصال بالمطور يفتح رابط صفحة المطوّر', (tester) async {
    String? openedUrl;
    await tester.pumpWidget(
      MaterialApp(
        home: AboutScreen(
          urlOpener: (url) async {
            openedUrl = url;
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('اتصال بالمطور'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(openedUrl, AboutScreen.developerPortfolioUrl);
    expect(openedUrl, 'https://mohamed5946.github.io/portfolio/');

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('وجهة حول البرنامج قبل أدوات المطور وظاهرة لغير المالك',
      (tester) async {
    expect(navDestinations.length, 12);
    // أدوات المطور قبل العملاء (وجهة المالك الأخيرة)؛ حول البرنامج
    // قبلها مباشرة ومفتوحة لكل الموظفين بلا كود.
    expect(navDestinations.last.id, 'customers');
    expect(navDestinations.last.ownerOnly, isTrue);
    final about = navDestinations.firstWhere((item) => item.id == 'about');
    expect(navDestinations.indexOf(about), 9);
    expect(about.ownerOnly, isFalse);
    expect(
      navDestinations
          .firstWhere((item) => item.id == 'settings')
          .ownerOnly,
      isTrue,
    );
    // الموظف يرى كل الوجهات ما عدا الإعدادات — وحول البرنامج منها.
    final staffVisible = navDestinations
        .where((item) => !item.ownerOnly)
        .map((item) => item.id)
        .toList();
    expect(staffVisible, contains('about'));
    expect(staffVisible, contains('devtools'));
    expect(staffVisible, isNot(contains('settings')));
  });
}
