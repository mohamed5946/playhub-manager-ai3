import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/db/app_database.dart';
import 'package:playhub_manager/src/data/db/sqlite_initializer.dart';
import 'package:playhub_manager/src/features/auth/login_intro.dart';
import 'package:playhub_manager/src/features/auth/login_screen.dart';
import 'package:playhub_manager/src/providers.dart';

/// مقبض فاشل: التهيئة ترمي — يحاكي غياب الفيديو على الجهاز.
class _FailingIntroHandle implements LoginIntroHandle {
  @override
  VoidCallback? onFinished;

  @override
  bool get isReady => false;

  @override
  Future<bool> initialize() async =>
      throw StateError('video unavailable');

  @override
  Future<void> play() async {}

  @override
  Widget buildView() => const SizedBox.shrink();

  @override
  Future<void> dispose() async {}
}

/// مقبض جاهز لا ينتهي وحده — الاختبار ينهيه يدويًا.
class _ReadyIntroHandle implements LoginIntroHandle {
  @override
  VoidCallback? onFinished;

  bool disposed = false;

  @override
  bool get isReady => true;

  @override
  Future<bool> initialize() async => true;

  @override
  Future<void> play() async {}

  @override
  Widget buildView() =>
      Container(key: const Key('intro-video'), color: Colors.blue);

  @override
  Future<void> dispose() async {
    disposed = true;
  }

  void finish() => onFinished?.call();
}

void main() {
  SqliteInitializer.initialize(useIsolate: false);

  Future<AppDatabase> pumpLogin(
    WidgetTester tester,
    LoginIntroHandle Function() factory,
  ) async {
    final database = await AppDatabase.openInMemory();
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
        ],
        child: MaterialApp(
          home: LoginScreen(introFactory: factory),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    return database;
  }

  Finder fallbackImage() => find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/images/login_last_frame.png',
      );

  testWidgets('فشل الفيديو يعرض الصورة الثابتة والبطاقة فورًا',
      (tester) async {
    final database = await pumpLogin(tester, () => _FailingIntroHandle());
    await tester.pump(const Duration(milliseconds: 300));

    expect(fallbackImage(), findsOneWidget);
    expect(find.text('دخول'), findsOneWidget);
    expect(find.text('سجل دخولك للمتابعة'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('النقر أثناء المقدمة يوقف الفيديو ويظهر البطاقة فورًا',
      (tester) async {
    final handle = _ReadyIntroHandle();
    final database = await pumpLogin(tester, () => handle);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('intro-video')), findsOneWidget);
    expect(find.text('دخول'), findsNothing);

    await tester.tapAt(tester.getCenter(find.byType(LoginScreen)));
    await tester.pump(const Duration(milliseconds: 700));

    expect(handle.disposed, isTrue);
    expect(find.byKey(const Key('intro-video')), findsNothing);
    expect(fallbackImage(), findsOneWidget);
    expect(find.text('دخول'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });

  testWidgets('انتهاء الفيديو يجمّد إطاره الأخير ويظهر البطاقة',
      (tester) async {
    final handle = _ReadyIntroHandle();
    final database = await pumpLogin(tester, () => handle);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('دخول'), findsNothing);

    handle.finish();
    await tester.pump(const Duration(milliseconds: 700));

    // الفيديو ما زال معروضًا (الإطار الأخير) خلف البطاقة.
    expect(find.byKey(const Key('intro-video')), findsOneWidget);
    expect(find.text('دخول'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await database.close();
  });
}
