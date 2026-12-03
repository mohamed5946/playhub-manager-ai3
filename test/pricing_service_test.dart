import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/group_play_mode.dart';
import 'package:playhub_manager/src/data/models/pricing_config.dart';
import 'package:playhub_manager/src/data/models/room_class.dart';
import 'package:playhub_manager/src/data/models/rounding_mode.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';

void main() {
  const service = PricingService();

  /// كل المبالغ بالأقروش: 60 جنيهًا في الساعة = 6000 قرش.
  PricingConfig config({
    RoundingMode rounding = RoundingMode.exact,
    int minMinutes = 0,
    int minAmount = 0,
    double vipMultiplier = 1.5,
    GroupPlayMode groupMode = GroupPlayMode.none,
    int groupAmount = 0,
    double groupPercent = 0,
    int groupRate = 0,
  }) =>
      PricingConfig(
        baseHourlyRate: 6000,
        roundingMode: rounding,
        minMinutes: minMinutes,
        minAmount: minAmount,
        vipMultiplier: vipMultiplier,
        groupPlayMode: groupMode,
        groupPlayAmount: groupAmount,
        groupPlayPercent: groupPercent,
        groupPlayHourlyRate: groupRate,
      );

  group('السعر المطبّق على الجلسة', () {
    test('يرث السعر الأساسي العام حين لا يكون للوحدة سعر خاص', () {
      final rate = service.effectiveHourlyRate(
        config: config(),
        sessionType: SessionType.payAsYouPlay,
        roomClass: RoomClass.standard,
      );

      expect(rate, 6000);
    });

    test('سعر الوحدة الخاص يتقدّم على السعر العام', () {
      final rate = service.effectiveHourlyRate(
        config: config(),
        sessionType: SessionType.payAsYouPlay,
        roomClass: RoomClass.standard,
        partitionHourlyRate: 9000,
      );

      expect(rate, 9000);
    });

    test('جلسة VIP تأخذ معامل الـ VIP على السعر العام', () {
      final rate = service.effectiveHourlyRate(
        config: config(),
        sessionType: SessionType.vip,
        roomClass: RoomClass.standard,
      );

      expect(rate, 9000);
    });

    test('اللاعب الإضافي يزيد السعر حسب قاعدة اللعب الجماعي', () {
      final fixed = service.effectiveHourlyRate(
        config: config(groupMode: GroupPlayMode.fixedAmount, groupAmount: 2000),
        sessionType: SessionType.payAsYouPlay,
        roomClass: RoomClass.standard,
        players: 3,
      );
      final percent = service.effectiveHourlyRate(
        config: config(groupMode: GroupPlayMode.percent, groupPercent: 10),
        sessionType: SessionType.payAsYouPlay,
        roomClass: RoomClass.standard,
        players: 2,
      );
      final independent = service.effectiveHourlyRate(
        config:
            config(groupMode: GroupPlayMode.independentRate, groupRate: 1500),
        sessionType: SessionType.payAsYouPlay,
        roomClass: RoomClass.standard,
        players: 2,
      );

      expect(fixed, 10000);
      expect(percent, 6600);
      expect(independent, 7500);
    });

    test('المعاملات النسبية تُقرَّب لفوق', () {
      final rate = service.effectiveHourlyRate(
        config: config(vipMultiplier: 1.555),
        sessionType: SessionType.vip,
        roomClass: RoomClass.standard,
      );

      expect(rate, 9330);
    });
  });

  group('حساب المدة والمبلغ', () {
    final start = DateTime(2026, 1, 1, 10);

    test('الحساب بالدقيقة يتصاعد لكل دقيقة بدأت', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 10, seconds: 1)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.exact,
      );

      expect(charge.billedMinutes, 11);
      expect(charge.playAmount, 1100);
    });

    test('التقريب لأعلى 5 دقائق', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 12)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.nearest5,
      );

      // W-07: التقريب لأعلى دائمًا — 12 دقيقة تصعد إلى 15 لا 10.
      expect(charge.billedMinutes, 15);
      expect(charge.playAmount, 1500);
    });

    test('التقريب لأعلى 15 دقيقة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 20)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.nearest15,
      );

      // W-07: 20 دقيقة تصعد إلى 30 لا 15.
      expect(charge.billedMinutes, 30);
    });

    test('أقل مدة تفرض حدًا أدنى على الدقائق', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 3)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.exact,
        minMinutes: 15,
      );

      expect(charge.billedMinutes, 15);
    });

    test('أقل مبلغ يفرض حدًا أدنى على المبلغ', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 2)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.exact,
        minAmount: 2500,
      );

      expect(charge.playAmount, 2500);
    });

    test('المدة الثابتة تُحتسب بسعرها ما دامت ضمن المدة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 30)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.exact,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      expect(charge.playAmount, 4000);
      expect(charge.billedMinutes, 30);
      expect(charge.fixedTimeEnded, isFalse);
    });

    test('تجاوز المدة الثابتة لا يزيد المبلغ ولا يعود للحساب بالساعة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 75)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.exact,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      expect(charge.playAmount, 4000);
      expect(charge.billedMinutes, 60);
      expect(charge.fixedTimeEnded, isTrue);
    });

    test('المدة الثابتة بلا سعر محدد تتوقف عند الحدّ المحدد', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 90)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.exact,
        fixedMinutes: 60,
      );

      expect(charge.billedMinutes, 60);
      expect(charge.playAmount, 6000);
      expect(charge.fixedTimeEnded, isTrue);
    });

    test('زمن الإيقاف المؤقت لا يُحتسب ضمن المدة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 30)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.exact,
        pausedSeconds: 600,
      );

      expect(charge.billedMinutes, 20);
    });
  });
}
