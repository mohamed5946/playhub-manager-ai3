import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/theme.dart';
import 'package:playhub_manager/core/widgets.dart';
import 'package:playhub_manager/features/dashboard/dashboard_screen.dart';
import 'package:playhub_manager/services/update_service.dart';

Widget _app(Widget child, Size size) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: SizedBox(width: size.width, height: size.height, child: child)),
      ),
    );

void main() {
  test('درجات المسافات موحدة 4/8/12/16/24/32', () {
    expect([SP.xs, SP.sm, SP.md, SP.lg, SP.xl, SP.xxl], [4, 8, 12, 16, 24, 32]);
    expect(SP.gap, 16);
    expect(SP.card, 24);
    expect(SP.btnH, 48);
    expect(SP.btnBigH, 56);
  });

  testWidgets('كل أنواع الأزرار بنفس الارتفاع الموحد', (t) async {
    t.view.physicalSize = const Size(1200, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(
      Row(children: [
        PHButton('أساسي', onTap: () {}),
        const SizedBox(width: SP.gap),
        PHButton('هادي', kind: BtnKind.soft, onTap: () {}),
        const SizedBox(width: SP.gap),
        PHButton('خطر', kind: BtnKind.danger, onTap: () {}),
        const SizedBox(width: SP.gap),
        PHButton('كبير', big: true, onTap: () {}),
      ]),
      const Size(1200, 800),
    ));
    final heights = t.widgetList<AnimatedContainer>(find.byType(AnimatedContainer)).map((c) => c.constraints?.minHeight).toList();
    // الارتفاع الفعلي من الحجم المرسوم
    final sizes = find.byType(PHButton).evaluate().map((e) => t.getSize(find.byWidget(e.widget)).height).toList();
    expect(sizes.sublist(0, 3), everyElement(SP.btnH));
    expect(sizes.last, SP.btnBigH);
    expect(heights, isNotEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('كروت إحصائية متساوية الارتفاع بلا overflow مع اسم طويل ورقم كبير', (t) async {
    for (final size in [const Size(1280, 800), const Size(700, 900), const Size(420, 1000)]) {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(_app(
        SingleChildScrollView(
          padding: const EdgeInsets.all(SP.page),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: StatTile(
                  label: 'إيراد اليوم من كل الغرف والباقات والمنتجات الإضافية',
                  icon: Icons.payments_rounded,
                  color: C.primary,
                  value: Text(compactEgpAr(1500000), style: T.num(32)),
                  foot: '1234 فاتورة',
                ),
              ),
              const SizedBox(width: SP.gap),
              Expanded(
                child: StatTile(
                  label: 'جلسات جارية',
                  icon: Icons.play_circle_rounded,
                  color: C.success,
                  value: Text(compactNumberAr(999950), style: T.num(32)),
                  foot: 'من 40 غرفة',
                ),
              ),
            ]),
          ),
        ),
        size,
      ));
      await t.pump(const Duration(milliseconds: 400));
      final tiles = find.byType(StatTile).evaluate().map((e) => t.getSize(find.byWidget(e.widget))).toList();
      expect(tiles[0].height, tiles[1].height, reason: 'ارتفاع موحد عند $size');
      expect(tiles[0].width, tiles[1].width, reason: 'عرض موحد عند $size');
      expect(t.takeException(), isNull, reason: 'بلا overflow عند $size');
    }
    addTearDown(t.view.reset);
  });

  test('فحص التحديث الصامت: مستقر أحدث فقط', () {
    GhRelease r(String tag, {bool pre = false}) =>
        GhRelease(tag: tag, name: tag, body: '', url: '', prerelease: pre);
    expect(UpdateService.newerStableTag([r('v1.3.6')]), isNull);
    expect(UpdateService.newerStableTag([r('v9.9.9', pre: true)]), isNull);
    expect(UpdateService.newerStableTag([r('v1.3.6'), r('v1.4.0')]), 'v1.4.0');
    expect(UpdateService.newerStableTag(const []), isNull);
  });
}
