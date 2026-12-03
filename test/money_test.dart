import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/core/utils/money.dart';

void main() {
  group('Money.parsePiasters', () {
    test('أرقام صحيحة وعشرية', () {
      expect(Money.parsePiasters('30'), 3000);
      expect(Money.parsePiasters('30.5'), 3050);
      expect(Money.parsePiasters('30.50'), 3050);
      expect(Money.parsePiasters('0.25'), 25);
    });

    test('تقريب لفوق للمليمات', () {
      // 5.455 جنيه = 545.5 قرش ← 546 قرشًا.
      expect(Money.parsePiasters('5.455'), 546);
      expect(Money.parsePiasters('5.451'), 546);
      expect(Money.parsePiasters('5.450'), 545);
    });

    test('الفاصلة الألفية تُقرأ ألفًا كاملة', () {
      expect(Money.parsePiasters('1,000'), 100000);
      expect(Money.parsePiasters('1,000,000'), 100000000);
      expect(Money.parsePiasters('1,000.50'), 100050);
    });

    test('الفاصلة العشرية (1,5)', () {
      expect(Money.parsePiasters('1,5'), 150);
      expect(Money.parsePiasters('2,75'), 275);
    });

    test('الأرقام المشرقية تُقرأ كما هي', () {
      expect(Money.parsePiasters('١٢٣'), 12300);
      expect(Money.parsePiasters('٣٠٫٥'), 3050);
    });

    test('الفارغ وغير الصالح والسالب يعيد null — لا رقم مخترَع', () {
      expect(Money.parsePiasters(''), isNull);
      expect(Money.parsePiasters('   '), isNull);
      expect(Money.parsePiasters('abc'), isNull);
      expect(Money.parsePiasters('12a'), isNull);
      expect(Money.parsePiasters('-5'), isNull);
      expect(Money.parsePiasters('-0.5'), isNull);
      expect(Money.parsePiasters('1.2.3'), isNull);
    });
  });

  group('Money.format', () {
    test('الجنيه بالرمز وأرقام غربية', () {
      expect(Money.format(3000), '30.00 EGP');
      expect(Money.format(100000), '1,000.00 EGP');
      expect(Money.format(0), '0.00 EGP');
      expect(Money.format(-500), '-5.00 EGP');
    });

    test('clampAtZero لا ينزل تحت الصفر', () {
      expect(Money.clampAtZero(-100), 0);
      expect(Money.clampAtZero(50), 50);
    });
  });
}
