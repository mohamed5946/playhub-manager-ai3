import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/data/settings.dart';
import 'package:playhub_manager/services/loyalty.dart';

/// نقاط الولاء — حساب صحيح بالقروش فقط.
/// القاعدة الافتراضية: كل 100 نقطة = 10 ج.م (من Settings.defaults).
void main() {
  group('pointsValue — للأسفل لأقرب قرش', () {
    test('القاعدة الافتراضية: 100 نقطة = 10 ج.م', () {
      expect(Loyalty.pointsValue(100), 10);
      expect(Loyalty.pointsValue(50), 5);
      expect(Loyalty.pointsValue(200), 20);
    });

    test('كسور القرش تُحذف للأسفل', () {
      // 1 نقطة = 0.1 ج.م بالضبط
      expect(Loyalty.pointsValue(1), 0.1);
      // 3 نقاط = 0.3 ج.م
      expect(Loyalty.pointsValue(3), 0.3);
    });

    test('صفر وسالب يعيدان صفرًا', () {
      expect(Loyalty.pointsValue(0), 0);
      expect(Loyalty.pointsValue(-10), 0);
    });

    test('قاعدة مخصصة: كل 50 نقطة = 7.5 ج.م', () {
      Settings.setForTest('loyalty_redeem_points', '50');
      Settings.setForTest('loyalty_redeem_egp', '7.5');
      expect(Loyalty.pointsValue(50), 7.5);
      expect(Loyalty.pointsValue(100), 15);
      // 1 نقطة = 0.15 ج.م
      expect(Loyalty.pointsValue(1), 0.15);
      // 7 نقاط = 1.05 ج.م
      expect(Loyalty.pointsValue(7), 1.05);
      // 3 نقاط = 0.45 ج.م
      expect(Loyalty.pointsValue(3), 0.45);
      Settings.setForTest('loyalty_redeem_points', '100');
      Settings.setForTest('loyalty_redeem_egp', '10');
    });
  });

  group('pointsNeeded — للأعلى (المحل لا يخسر قرشًا)', () {
    test('القاعدة الافتراضية', () {
      expect(Loyalty.pointsNeeded(10), 100);
      expect(Loyalty.pointsNeeded(5), 50);
      expect(Loyalty.pointsNeeded(0.1), 1);
    });

    test('التقريب للأعلى عند الكسر', () {
      // 0.05 ج.م = 5 قروش تحتاج نصف نقطة → نقطة واحدة
      expect(Loyalty.pointsNeeded(0.05), 1);
      // 10.01 ج.م تحتاج 100.1 نقطة → 101
      expect(Loyalty.pointsNeeded(10.01), 101);
    });

    test('قيمة النقاط المحسوبة تغطي المبلغ دائمًا', () {
      for (final amount in [0.37, 1.23, 9.99, 25.5, 100.0, 333.33]) {
        final needed = Loyalty.pointsNeeded(amount);
        expect(Loyalty.pointsValue(needed), greaterThanOrEqualTo(amount));
      }
    });

    test('صفر وسالب يعيدان صفرًا', () {
      expect(Loyalty.pointsNeeded(0), 0);
      expect(Loyalty.pointsNeeded(-5), 0);
    });
  });

  group('enabled / ruleText', () {
    test('مفعّلة بالقاعدة الافتراضية', () {
      expect(Loyalty.enabled, isTrue);
      expect(Loyalty.ruleText, contains('100'));
      expect(Loyalty.ruleText, contains('10'));
    });

    test('غير مفعّلة عند قاعدة صفرية', () {
      Settings.setForTest('loyalty_redeem_points', '0');
      expect(Loyalty.enabled, isFalse);
      expect(Loyalty.pointsValue(100), 0);
      expect(Loyalty.pointsNeeded(10), 0);
      Settings.setForTest('loyalty_redeem_points', '100');
    });
  });
}
