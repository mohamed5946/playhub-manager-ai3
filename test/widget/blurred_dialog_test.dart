import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/core/widgets/blurred_dialog.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/features/settings/partition_editor_dialog.dart';
import 'package:playhub_manager/src/providers.dart';

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  testWidgets('الحوار المموّه يغطي الشاشة كلها ويُغلق بالنقر خارجه',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showBlurredDialog<void>(
                context: tester.element(find.text('افتح')),
                builder: (_) => const Dialog(
                  child: SizedBox(
                    width: 1000,
                    height: 120,
                    child: Center(child: Text('حوار تجريبي')),
                  ),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('حوار تجريبي'), findsOneWidget);
    // طبقة التمويه بملء الشاشة.
    final blur = find.byType(BackdropFilter);
    expect(blur, findsOneWidget);
    expect(tester.getSize(blur), const Size(1280, 720));
    // العرض الأقصى 560 رغم أن المحتوى 1000.
    expect(tester.getSize(find.byType(Dialog)).width, 560);

    // النقر خارج الحوار يغلقه.
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('حوار تجريبي'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الورقة السفلية المموّهة تظهر فوق خلفية مموّهة وتُغلق بالنقر خارجها',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showBlurredBottomSheet<void>(
                context: tester.element(find.text('افتح')),
                backgroundColor: Colors.white,
                builder: (_) => const SizedBox(
                  height: 200,
                  child: Center(child: Text('ورقة تجريبية')),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('ورقة تجريبية'), findsOneWidget);
    final blur = find.byType(BackdropFilter);
    expect(blur, findsOneWidget);
    expect(tester.getSize(blur), const Size(1280, 720));

    await tester.tapAt(const Offset(640, 50));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('ورقة تجريبية'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ورقة قابلة للسحب (مثل المنيو) تُغلق بالنقر خارجها — طبقة التمويه لا تبتلع النقرة',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showBlurredBottomSheet<void>(
                context: tester.element(find.text('افتح')),
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) => DraggableScrollableSheet(
                  initialChildSize: 0.86,
                  minChildSize: 0.5,
                  maxChildSize: 0.96,
                  expand: false,
                  builder: (_, controller) => ListView(
                    controller: controller,
                    children: const <Widget>[
                      SizedBox(
                          height: 400,
                          child: Center(child: Text('ورقة تجريبية'))),
                    ],
                  ),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('ورقة تجريبية'), findsOneWidget);
    // النقر على الحاجز فوق الورقة يغلقها (انحدار v1.0.6: النقرة كانت
    // تضيع في طبقة التمويه فتبقى ورقة المنيو مفتوحة في جولة لقطات CI).
    await tester.tapAt(const Offset(640, 50));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('ورقة تجريبية'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('حوار إضافة Partition لا يتجاوز 560px ولا يفيض عند تكبير الخط',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    final database = await AppDatabase.openInMemory();
    addTearDown(database.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showBlurredDialog<bool>(
                  context: tester.element(find.text('افتح')),
                  builder: (_) => const PartitionEditorDialog(),
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('إضافة Partition جديد'), findsOneWidget);
    expect(tester.getSize(find.byType(Dialog)).width, 560);
    expect(tester.takeException(), isNull);
  });
}
