import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/format.dart';
import 'package:playhub_manager/core/theme.dart';
import 'package:playhub_manager/core/widgets.dart';
import 'package:playhub_manager/features/shell/app_shell.dart';

/// v1.3.7 — القائمة الجانبية والثيم والتنسيق:
/// عناوين أقسام مميزة بلا تكرار، تاريخ باسم الشهر، لون شارة حسب المعنى،
/// عنوان نافذة باسم البرنامج، وخريطة ألوان دلالية وتوكنز زجاج موحدة.
void main() {
  group('القائمة الجانبية', () {
    test('لا تكرار: عنوان القسم لا يساوي أي عنصر، وكل عنصر مرة واحدة', () {
      final labels = [for (final g in kNav) for (final n in g.$2) n.label];
      expect(labels.toSet().length, labels.length, reason: 'عنصر مكرر في القائمة');
      for (final g in kNav) {
        expect(labels.contains(g.$1), isFalse,
            reason: 'عنوان القسم «${g.$1}» مكرر كعنصر قائمة');
      }
      // الإعدادات موجودة مرة واحدة (تُثبّت أسفل القائمة عند العرض).
      expect(kNav.expand((g) => g.$2).where((n) => n.id == 'settings').length, 1);
    });

    testWidgets('عنوان القسم أصغر وأبهت وبلا أيقونة — لا يبدو زرًا', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: NavSectionHeader('المالية')),
        ),
      );
      expect(find.byType(Icon), findsNothing);
      expect(find.byType(Pressable), findsNothing);
      final text = tester.widget<Text>(find.text('المالية'));
      expect(text.style!.fontSize, lessThan(13));
      expect(text.style!.color, C.neutralFaint);
      // ارتفاع ثابت: العنوان الثابت أثناء السكرول لا يُقصّ.
      expect(tester.getSize(find.byType(NavSectionHeader)).height, kNavSectionHeight);
    });

    test('القائمة مضغوطة: عنصر وعنوان أقصر من قبل', () {
      expect(kNavTileHeight, lessThan(48));
      expect(kNavSectionHeight, lessThan(36));
    });
  });

  group('التاريخ باسم الشهر', () {
    final dec8 = DateTime(2026, 12, 8).millisecondsSinceEpoch;
    test('fmtDate يوم وشهر بالاسم وسنة', () {
      expect(fmtDate(dec8), '8 ديسمبر 2026');
      expect(fmtDate(dec8).contains('/'), isFalse);
    });
    test('fmtDayMonth بلا سنة للعناوين والمحاور', () {
      expect(fmtDayMonth(dec8), '8 ديسمبر');
    });
    test('fmtIsoDay يحوّل تاريخ قاعدة البيانات', () {
      expect(fmtIsoDay('2026-12-08'), '8 ديسمبر 2026');
      expect(fmtIsoDay('2026-12-08', withYear: false), '8 ديسمبر');
      expect(fmtIsoDay('غير صالح'), 'غير صالح');
    });
    test('كل الشهور لها أسماء عربية', () {
      expect(kMonthNames.length, 12);
      expect(fmtDate(DateTime(2026, 1, 1).millisecondsSinceEpoch), '1 يناير 2026');
    });
  });

  group('لون الشارة حسب المعنى', () {
    test('نزول الإيراد أحمر وطلوعه أخضر', () {
      expect(deltaColor(-5, meaning: DeltaMeaning.higherIsGood), C.danger);
      expect(deltaColor(5, meaning: DeltaMeaning.higherIsGood), C.success);
    });
    test('نزول المصروفات/المرتجعات أخضر وطلوعها أحمر', () {
      expect(deltaColor(-5, meaning: DeltaMeaning.lowerIsGood), C.success);
      expect(deltaColor(5, meaning: DeltaMeaning.lowerIsGood), C.danger);
    });
    test('الصفر محايد', () {
      expect(deltaColor(0), C.neutralFaint);
      expect(deltaColor(0, meaning: DeltaMeaning.lowerIsGood), C.neutralFaint);
    });
    testWidgets('DeltaPill سهمه للاتجاه ولونه للحكم', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DeltaPill(-12.5, meaning: DeltaMeaning.lowerIsGood, suffix: 'مرتجعات'),
          ),
        ),
      );
      expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
      expect(find.text('12.5% مرتجعات'), findsOneWidget);
      final pill = tester.widget<StatusPill>(find.byType(StatusPill));
      expect(pill.color, C.success);
    });
  });

  group('عنوان النافذة والألوان الدلالية والزجاج', () {
    test('عنوان النافذة باسم البرنامج لا باسم الملف التنفيذي', () {
      expect(kAppTitle, 'PlayHub Manager');
      expect(kAppTitle.contains('_'), isFalse);
    });
    test('لكل معنى لون واحد والأسماء القديمة بنفس القيم', () {
      expect(C.success, C.green);
      expect(C.danger, C.red);
      expect(C.warning, C.amber);
      expect(C.primary, C.cyan);
      final meanings = {C.primary, C.success, C.danger, C.warning, C.neutral};
      expect(meanings.length, 5, reason: 'معنيان بنفس اللون');
    });
    test('خريطة ألوان Apple للوضع الغامق بقيمها النظامية', () {
      expect(C.primary, const Color(0xFF0A84FF));
      expect(C.primaryDeep, const Color(0xFF0A84FF));
      expect(C.primarySoft, const Color(0xFF64D2FF));
      expect(C.success, const Color(0xFF30D158));
      expect(C.danger, const Color(0xFFFF453A));
      expect(C.warning, const Color(0xFFFF9F0A));
      expect(C.bg, const Color(0xFF000000));
      expect(C.bg2, const Color(0xFF1C1C1E));
      expect(C.card, const Color(0xFF1C1C1E));
      expect(C.cardTop, const Color(0xFF2C2C2E));
      expect(C.cardBottom, const Color(0xFF1C1C1E));
      expect(C.line, const Color(0xA6545458));
      expect(C.text, const Color(0xFFFFFFFF));
      expect(C.text2, const Color(0x99EBEBF5));
      expect(C.text3, const Color(0x4DEBEBF5));
    });
    test('توكنز الزجاج: شفافية واضحة ولمعة وبلور للعايم فقط', () {
      expect(G.fillTop, greaterThan(G.fillBottom));
      expect(G.fillTop, lessThan(0.2), reason: 'شفافية لا تعتيم');
      expect(G.edge.alpha, greaterThan(25));
      expect(G.specular.alpha, greaterThan(G.edge.alpha), reason: 'الحافة ألمع من الحد');
      expect(G.blur, inInclusiveRange(8, 18), reason: 'بلور خفيف لا ثقيل');
    });
    testWidgets('Glass يرسم اللمعة والحافة اللامعة فوق سطحه', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Glass(child: Text('محتوى'))),
        ),
      );
      expect(find.text('محتوى'), findsOneWidget);
      // طبقة اللمعة + خط الحافة العلوية.
      expect(find.byType(DecoratedBox), findsAtLeastNWidgets(2));
    });
  });

  group('أسماء لا تُقص وحالة فاضية بإرشاد وزر', () {
    testWidgets('NameText يلتف ولا يستخدم النقط', (tester) async {
      const name = 'اسم عميل طويل جدًا لا يجب أن يُقصّ بنقط أبدًا في الجدول';
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SizedBox(width: 120, child: NameText(name)))),
      );
      final text = tester.widget<Text>(find.text(name));
      expect(text.overflow, isNot(TextOverflow.ellipsis));
      expect(text.softWrap, isTrue);
      expect(find.byType(Tooltip), findsOneWidget);
    });
    testWidgets('EmptyState يعرض الإرشاد وزر الإجراء ويعمل', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmptyState(
              icon: Icons.inbox_rounded,
              title: 'لا توجد بيانات بعد',
              hint: 'ستظهر البيانات هنا فور تسجيل أول حركة',
              actionLabel: 'تسجيل حركة',
              onAction: () => tapped = true,
            ),
          ),
        ),
      );
      expect(find.text('ستظهر البيانات هنا فور تسجيل أول حركة'), findsOneWidget);
      await tester.tap(find.text('تسجيل حركة'));
      expect(tapped, isTrue);
    });
    testWidgets('جدول فارغ يعرض إرشادًا افتراضيًا', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: PHTable(headers: ['الاسم'], rows: [])),
        ),
      );
      expect(find.text('لا توجد بيانات بعد'), findsOneWidget);
      expect(find.text('ستظهر البيانات هنا فور تسجيل أول حركة'), findsOneWidget);
    });
  });

  group('تسميات عربية موحدة', () {
    test('لا إنجليزية في تسميات العرض الموحدة', () {
      for (final label in [kLabelPayg, kLabelSingle, kLabelMulti, kLabelRoom, kLabelVip]) {
        expect(RegExp(r'[A-Za-z]').hasMatch(label), isFalse, reason: label);
      }
    });
  });
}
