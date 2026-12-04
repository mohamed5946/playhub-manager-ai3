import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/core/widgets/app_toast.dart';

void main() {
  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () =>
                    showToast(context, 'تم الحفظ بنجاح'),
                child: const Text('أظهر التنبيه'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('التنبيه يظهر فوق الصفحة بلا ScaffoldMessenger ويختفي وحده',
      (tester) async {
    await pumpHost(tester);

    await tester.tap(find.text('أظهر التنبيه'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('تم الحفظ بنجاح'), findsOneWidget);
    expect(find.byIcon(Icons.info_outline), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('تم الحفظ بنجاح'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('تنبيه الخطأ مميز بأيقونة حمراء وزر الإغلاق يخفيه فورًا',
      (tester) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              captured = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await tester.pump();

    showToast(captured, 'تعذّر البدء', type: AppToastType.error);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('تعذّر البدء'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('تعذّر البدء'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('تنبيه جديد يستبدل التنبيه الحالي', (tester) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              captured = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await tester.pump();

    showToast(captured, 'الأول');
    await tester.pump(const Duration(milliseconds: 300));
    showToast(captured, 'الثاني', type: AppToastType.success);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('الأول'), findsNothing);
    expect(find.text('الثاني'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
