import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/widgets.dart';

/// PHDropdown (القائمة المنسدلة المستخدمة لاختيار العميل وغيره) يجب أن يفتح
/// قائمته عند الضغط ويختار العنصر — تحقق من أن الودجت نفسه سليم.
void main() {
  testWidgets('PHDropdown opens menu and selects an item', (tester) async {
    int? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: PHDropdown<int?>(
                label: 'العميل (اختياري)',
                value: selected,
                items: const [
                  DropdownMenuItem<int?>(value: null, child: Text('بدون عميل')),
                  DropdownMenuItem<int?>(value: 1, child: Text('عميل اختبار')),
                ],
                onChanged: (v) => selected = v,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('بدون عميل'), findsOneWidget);

    await tester.tap(find.byType(DropdownButtonFormField<int?>));
    await tester.pumpAndSettle();
    // القائمة مفتوحة: العنصران ظاهران
    expect(find.text('عميل اختبار'), findsOneWidget);

    await tester.tap(find.text('عميل اختبار'));
    await tester.pumpAndSettle();
    expect(selected, 1);
  });
}
