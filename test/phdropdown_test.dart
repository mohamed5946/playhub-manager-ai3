import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/theme.dart';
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

    // الضغط على الحقل يفتح القائمة الزجاجية (Glass مع blur) لا اللوحة السادة.
    await tester.tap(find.text('بدون عميل'));
    await tester.pumpAndSettle();
    expect(find.byType(Glass), findsWidgets);
    // القائمة مفتوحة: العنصران ظاهران
    expect(find.text('عميل اختبار'), findsOneWidget);

    await tester.tap(find.text('عميل اختبار'));
    await tester.pumpAndSettle();
    expect(selected, 1);
  });

  testWidgets('PHDropdown compact renders a small field without a label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 200,
              child: PHDropdown<int?>(
                label: 'الوحدة',
                value: 1,
                compact: true,
                items: const [
                  DropdownMenuItem<int?>(value: null, child: Text('احتياطي')),
                  DropdownMenuItem<int?>(value: 1, child: Text('Partition 1')),
                ],
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Partition 1'), findsOneWidget);
    expect(find.text('الوحدة'), findsNothing);
    final box = tester.getSize(find.byType(PHDropdown<int?>));
    expect(box.height, 40);
  });
}
