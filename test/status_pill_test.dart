import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/widgets.dart';

/// حبة الحالة الخضراء (مقبوضات / نشط / محدثة) يجب أن تكون بحجم محتواها —
/// شكوى ميدانية: الحبة كانت تتمدد وتضغط الخلايا المجاورة في الجداول.
void main() {
  testWidgets('StatusPill sizes to its content, never stretches to parent', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            child: StatusPill('نشط', Colors.green),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // الحاوية الداخلية للحبة (التي تحمل النص) — عرضها = عرض النص + البادنج فقط.
    final container = tester.widget<Container>(find.byType(Container).first);
    final box = tester.getSize(find.byType(Container).first);
    expect(box.width, lessThan(150), reason: 'pill container must hug its text, not fill 400px');
    expect(container.padding, isNotNull);
  });

  testWidgets('long pill text still fits content', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 400,
            child: StatusPill('مقبوضات', Colors.green),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final box = tester.getSize(find.byType(Container).first);
    expect(box.width, lessThan(200));
    expect(find.text('مقبوضات'), findsOneWidget);
  });
}
