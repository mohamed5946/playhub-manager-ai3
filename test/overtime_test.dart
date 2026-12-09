import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/services/pricing.dart';

/// v1.3.3 — الوقت الإضافي للجلسات محددة المدة: بلوكات 15 دقيقة مبدوءة،
/// وسعر البلوك = ربع سعر الساعة مرفوعًا لأقرب جنيه (بالقروش الصحيحة).
void main() {
  group('overtimeBlocks — أي دقيقة زيادة تفتح بلوكًا كاملًا', () {
    test('0 or negative minutes = 0 blocks', () {
      expect(Pricing.overtimeBlocks(0), 0);
      expect(Pricing.overtimeBlocks(-5), 0);
    });

    test('1–15 minutes = 1 block', () {
      expect(Pricing.overtimeBlocks(1), 1);
      expect(Pricing.overtimeBlocks(14), 1);
      expect(Pricing.overtimeBlocks(15), 1);
    });

    test('16–30 minutes = 2 blocks, 31–45 = 3 blocks', () {
      expect(Pricing.overtimeBlocks(16), 2);
      expect(Pricing.overtimeBlocks(30), 2);
      expect(Pricing.overtimeBlocks(31), 3);
      expect(Pricing.overtimeBlocks(45), 3);
      expect(Pricing.overtimeBlocks(46), 4);
    });
  });

  group('overtimeBlockPiasters — ربع الساعة مرفوعًا لأقرب جنيه', () {
    test('30 EGP/hour = 8 EGP per block', () {
      expect(Pricing.overtimeBlockPiasters(30), 800);
    });

    test('40 EGP/hour = 10 EGP per block', () {
      expect(Pricing.overtimeBlockPiasters(40), 1000);
    });

    test('35 EGP/hour = 9 EGP per block (8.75 rounds up)', () {
      expect(Pricing.overtimeBlockPiasters(35), 900);
    });

    test('25 EGP/hour = 7 EGP per block (6.25 rounds up)', () {
      expect(Pricing.overtimeBlockPiasters(25), 700);
    });

    test('60 EGP/hour = 15 EGP per block (exact quarter)', () {
      expect(Pricing.overtimeBlockPiasters(60), 1500);
    });
  });

  group('overtimeAmount — بلوكات × سعر البلوك', () {
    test('15 minutes over at 30 EGP/hour = 8 EGP', () {
      expect(Pricing.overtimeAmount(overtimeMinutes: 15, hourlyEgp: 30), 8);
    });

    test('16 minutes over at 30 EGP/hour = 16 EGP (2 blocks)', () {
      expect(Pricing.overtimeAmount(overtimeMinutes: 16, hourlyEgp: 30), 16);
    });

    test('no overrun = 0', () {
      expect(Pricing.overtimeAmount(overtimeMinutes: 0, hourlyEgp: 30), 0);
    });
  });
}
