import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/core/widgets/western_date_picker.dart';

void main() {
  testWidgets('منتقي التاريخ يعرض أرقامًا غربية مع تسميات عربية',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showWesternDatePicker(
                context: tester.element(find.text('اختر')),
                initialDate: DateTime(2026, 12, 4),
                firstDate: DateTime(2024),
                lastDate: DateTime(2026, 12, 31),
              ),
              child: const Text('اختر'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('اختر'));
    await tester.pump(const Duration(milliseconds: 300));

    // رأس التقويم بالأرقام الغربية (en_US) لا الشرقية.
    expect(find.textContaining('2026'), findsWidgets);
    expect(find.textContaining('٢٠٢٦'), findsNothing);
    // التسميات عربية كما هو مطلوب.
    expect(find.text('اختر يوم'), findsOneWidget);
    expect(find.text('حسنًا'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
