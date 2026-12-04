import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/pricing_config.dart';
import 'package:playhub_manager/src/data/models/room_class.dart';
import 'package:playhub_manager/src/data/models/rounding_mode.dart';
import 'package:playhub_manager/src/data/models/session_type.dart';
import 'package:playhub_manager/src/data/services/pricing_service.dart';

void main() {
  const service = PricingService();

  /// كل المبالغ بالأقروش: 60 جنيهًا في الساعة = 6000 قرش.
  PricingConfig config({
    RoundingMode rounding = RoundingMode.perMinute,
    int baseRate = 6000,
    int multiRate = 9000,
    int minMinutes = 0,
    int minAmount = 0,
    double vipMultiplier = 1.5,
  }) =>
      PricingConfig(
        baseHourlyRate: baseRate,
        multiHourlyRate: multiRate,
        roundingMode: rounding,
        minMinutes: minMinutes,
        minAmount: minAmount,
        vipMultiplier: vipMultiplier,
        groupPlayMode: PricingConfig.empty.groupPlayMode,
        groupPlayAmount: 0,
        groupPlayPercent: 0,
        groupPlayHourlyRate: 0,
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

    test('سعر الوحدة الخاص يلغي VIP والفردي/المالتي', () {
      final rate = service.effectiveHourlyRate(
        config: config(),
        sessionType: SessionType.vip,
        roomClass: RoomClass.vip,
        partitionHourlyRate: 9000,
        players: 3,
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

    test('لاعب واحد يأخذ السعر الفردي وأكثر من لاعب يأخذ المالتي', () {
      final single = service.effectiveHourlyRate(
        config: config(),
        sessionType: SessionType.payAsYouPlay,
        roomClass: RoomClass.standard,
        players: 1,
      );
      final multi = service.effectiveHourlyRate(
        config: config(),
        sessionType: SessionType.payAsYouPlay,
        roomClass: RoomClass.standard,
        players: 3,
      );

      expect(single, 6000);
      expect(multi, 9000);
    });

    test('VIP يطبَّق فوق سعر المالتي المختار', () {
      final rate = service.effectiveHourlyRate(
        config: config(),
        sessionType: SessionType.vip,
        roomClass: RoomClass.standard,
        players: 2,
      );

      expect(rate, 13500);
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
        roundingMode: RoundingMode.perMinute,
      );

      expect(charge.billedMinutes, 11);
      expect(charge.playAmount, 1100);
    });

    test('التقريب لأعلى نص ساعة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 31)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perHalfHour,
      );

      expect(charge.billedMinutes, 60);
      expect(charge.playAmount, 6000);
    });

    test('التقريب لأعلى ساعة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 61)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perHour,
      );

      expect(charge.billedMinutes, 120);
      expect(charge.playAmount, 12000);
    });

    test('الأسماء القديمة للتقريب تُقرأ بالدقيقة', () {
      expect(RoundingMode.fromName('exact'), RoundingMode.perMinute);
      expect(RoundingMode.fromName('nearest5'), RoundingMode.perMinute);
      expect(RoundingMode.fromName('nearest15'), RoundingMode.perMinute);
    });

    test('أقل مدة تفرض حدًا أدنى على الدقائق', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 3)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        minMinutes: 15,
      );

      expect(charge.billedMinutes, 15);
    });

    test('أقل مبلغ يفرض حدًا أدنى على المبلغ', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 2)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        minAmount: 2500,
      );

      expect(charge.playAmount, 2500);
    });

    test('المدة الثابتة تُحتسب بسعرها ما دامت ضمن المدة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 30)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      expect(charge.playAmount, 4000);
      expect(charge.basePlayAmount, 4000);
      expect(charge.billedMinutes, 30);
      expect(charge.isOvertime, isFalse);
      expect(charge.overtimeMinutes, 0);
      expect(charge.overtimeAmountPiasters, 0);
    });

    test('تجاوز المدة الثابتة يضيف وقتًا إضافيًا ببلوكات 15 دقيقة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 75)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      // 15 دقيقة زيادة = بلوك واحد × 1500 قرش (6000 ÷ 4).
      expect(charge.playAmount, 5500);
      expect(charge.basePlayAmount, 4000);
      expect(charge.billedMinutes, 75);
      expect(charge.isOvertime, isTrue);
      expect(charge.overtimeMinutes, 15);
      expect(charge.overtimeAmountPiasters, 1500);
    });

    test('الجلسة الثابتة تتجاهل اختيار التقريب في سعر المدة لكن الزيادة ببلوكات', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 61)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perHour,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      expect(charge.playAmount, 5500);
      expect(charge.basePlayAmount, 4000);
      expect(charge.billedMinutes, 61);
      expect(charge.isOvertime, isTrue);
      expect(charge.overtimeMinutes, 1);
    });

    test('المدة الثابتة بلا سعر محدد تُحاسَب بالساعة كاملة بلا وقت إضافي', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 90)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        fixedMinutes: 60,
      );

      expect(charge.billedMinutes, 90);
      expect(charge.playAmount, 9000);
      expect(charge.basePlayAmount, 9000);
      expect(charge.isOvertime, isFalse);
      expect(charge.overtimeMinutes, 0);
    });

    test('زمن الإيقاف المؤقت لا يُحتسب ضمن المدة', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 30)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        pausedSeconds: 600,
      );

      expect(charge.billedMinutes, 20);
    });
  });

  group('الوقت الإضافي للجلسة الثابتة', () {
    final start = DateTime(2026, 1, 1, 10);

    test('المثال المعتمد: 60 دقيقة محجوزة بـ 40 جنيهًا ثم 120 دقيقة = 80 جنيهًا', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 120)),
        effectiveHourlyRate: 4000,
        roundingMode: RoundingMode.perMinute,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      // 60 دقيقة زيادة = 4 بلوكات × 1000 قرش (4000 ÷ 4).
      expect(charge.basePlayAmount, 4000);
      expect(charge.overtimeMinutes, 60);
      expect(charge.overtimeAmountPiasters, 4000);
      expect(charge.playAmount, 8000);
      expect(charge.isOvertime, isTrue);
    });

    test('دقيقة واحدة زيادة = بلوك كامل', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 61)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      expect(charge.overtimeMinutes, 1);
      expect(charge.overtimeAmountPiasters, 1500);
      expect(charge.playAmount, 5500);
    });

    test('16 دقيقة زيادة = بلوكان', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 76)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      expect(charge.overtimeMinutes, 16);
      expect(charge.overtimeAmountPiasters, 3000);
      expect(charge.playAmount, 7000);
    });

    test('سعر الساعة 45 جنيهًا يجعل البلوك 12 جنيهًا (تقريب لفوق)', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 75)),
        effectiveHourlyRate: 4500,
        roundingMode: RoundingMode.perMinute,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      // 4500 ÷ 4 = 1125 قرشًا ← 1200 قرشًا (12 جنيهًا).
      expect(charge.overtimeMinutes, 15);
      expect(charge.overtimeAmountPiasters, 1200);
      expect(charge.playAmount, 5200);
    });

    test('عند المدة المحجوزة بالضبط لا يوجد وقت إضافي', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 60)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      expect(charge.isOvertime, isFalse);
      expect(charge.overtimeMinutes, 0);
      expect(charge.overtimeAmountPiasters, 0);
      expect(charge.playAmount, 4000);
    });

    test('الوقت المتوقف لا يتراكم عليه وقت إضافي', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 90)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
        pausedSeconds: 1800,
        fixedMinutes: 60,
        fixedAmount: 4000,
      );

      // 90 دقيقة − 30 متوقفة = 60 فعلية — داخل المدة المحجوزة.
      expect(charge.isOvertime, isFalse);
      expect(charge.overtimeMinutes, 0);
      expect(charge.playAmount, 4000);
    });

    test('الجلسة المفتوحة بلا وقت إضافي', () {
      final charge = service.charge(
        startedAt: start,
        now: start.add(const Duration(minutes: 90)),
        effectiveHourlyRate: 6000,
        roundingMode: RoundingMode.perMinute,
      );

      expect(charge.isOvertime, isFalse);
      expect(charge.overtimeMinutes, 0);
      expect(charge.overtimeAmountPiasters, 0);
      expect(charge.basePlayAmount, 9000);
      expect(charge.playAmount, 9000);
    });
  });
}
