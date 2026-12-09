import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/widgets.dart';

/// الـ toast على شكل جزيرة (Dynamic Island): يظهر من الأسفل،
/// والضغط عليه يستدعي onIslandToastTap (فتح نافذة التنبيهات في AppShell).
void main() {
  testWidgets('toast appears as a small pill and tap fires onIslandToastTap', (tester) async {
    var tapped = false;
    onIslandToastTap = (_) => tapped = true;
    addTearDown(() => onIslandToastTap = null);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => toast(context, 'تم الحفظ'),
                child: const Text('show'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('show'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('تم الحفظ'), findsOneWidget);

    // الحبة صغيرة — عرضها أقل بكثير من عرض الشاشة (ليست بانرًا عريضًا).
    final pill = tester.getSize(find.byType(Container).last);
    expect(pill.width, lessThan(500));

    // الضغط على الحبة يستدعي الإجراء المسجّل.
    await tester.tap(find.text('تم الحفظ'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
    expect(find.text('تم الحفظ'), findsNothing);
  });

  testWidgets('error toast shows and auto-dismisses', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => toast(context, 'خطأ ما', error: true),
                child: const Text('show'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('show'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('خطأ ما'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(find.text('خطأ ما'), findsNothing);
  });
}
