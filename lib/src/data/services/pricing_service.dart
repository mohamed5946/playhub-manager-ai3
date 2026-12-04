import '../../core/utils/money.dart';
import '../models/pricing_config.dart';
import '../models/room_class.dart';
import '../models/rounding_mode.dart';
import '../models/session_type.dart';

/// نتيجة حساب المدة المستحقة ومبلغ اللعب — كل المبالغ بالأقروش.
class SessionCharge {
  const SessionCharge({
    required this.elapsed,
    required this.billedMinutes,
    required this.playAmount,
    required this.basePlayAmount,
    this.overtimeMinutes = 0,
    this.overtimeAmountPiasters = 0,
    this.isOvertime = false,
  });

  /// المدة الفعلية منذ بدء الجلسة حتى الآن.
  final Duration elapsed;

  /// الدقائق التي تُحتسب في الفاتورة بعد التقريب.
  final int billedMinutes;

  /// مبلغ اللعب المستحق بالأقروش — السعر الأساسي + الوقت الإضافي (لو حُصّل).
  final int playAmount;

  /// السعر الأساسي للجلسة بالأقروش — سعر المدة المحجوزة للثابتة،
  /// أو مبلغ الساعة للجلسة المفتوحة؛ بلا وقت إضافي.
  final int basePlayAmount;

  /// دقائق الوقت الإضافي الكاملة بعد المدة المحجوزة (0 للجلسة المفتوحة).
  final int overtimeMinutes;

  /// مبلغ الوقت الإضافي بالأقروش (0 لو لا يوجد).
  final int overtimeAmountPiasters;

  /// تجاوزت الجلسة الثابتة مدتها المحجوزة — تستمر وتتراكم عليها
  /// زيادة، لا تتوقف ولا يُجمَّد حسابها.
  final bool isOvertime;
}

/// حساب سعر الساعة وقواعد التقريب حسب سياسة الأدمن.
class PricingService {
  const PricingService();

  /// السعر المطبّق على الجلسة بالأقروش — ترتيب الأولوية:
  /// سعر الوحدة الخاص يفوز مباشرة (بلا VIP وبلا فردي/مالتي)،
  /// وإلا فردي (لاعب واحد) أو مالتي (أكثر من لاعب)،
  /// ومعامل VIP فوق السعر المختار لجلسات VIP فقط.
  int effectiveHourlyRate({
    required PricingConfig config,
    required SessionType sessionType,
    required RoomClass roomClass,
    int? partitionHourlyRate,
    int players = 1,
  }) {
    if (partitionHourlyRate != null && partitionHourlyRate > 0) {
      return partitionHourlyRate;
    }
    final base =
        players > 1 ? config.multiHourlyRate : config.baseHourlyRate;
    if (sessionType == SessionType.vip || roomClass == RoomClass.vip) {
      return Money.ceilMul(base, config.vipMultiplier);
    }
    return base;
  }

  /// يحسب المدة المستحقة ومبلغ اللعب لجلسة مفتوحة.
  ///
  /// الجلسة الثابتة (ثابتة المدة): سعرها الأساسي هو `fixedAmount`
  /// مهما طالت، وما يتجاوز المدة المحجوزة يُحسَب وقتًا إضافيًا
  /// ببلوكات 15 دقيقة بدأت — كل بلوك = سعر الساعة ÷ 4 مقربًا
  /// لفوق إلى أقرب جنيه. الجلسة لا تتوقف ولا يُجمَّد حسابها.
  SessionCharge charge({
    required DateTime startedAt,
    required DateTime now,
    required int effectiveHourlyRate,
    required RoundingMode roundingMode,
    int minMinutes = 0,
    int minAmount = 0,
    int pausedSeconds = 0,
    DateTime? pausedAt,
    int? fixedMinutes,
    int? fixedAmount,
  }) {
    final reference = pausedAt ?? now;
    var elapsed = reference.difference(startedAt) -
        Duration(seconds: pausedSeconds < 0 ? 0 : pausedSeconds);
    if (elapsed.isNegative) {
      elapsed = Duration.zero;
    }

    final minutes = elapsed.inMilliseconds / 60000.0;
    // التقريب دائمًا لفوق إلى أقرب خطوة (1 / 30 / 60 دقيقة):
    // 31 دقيقة بالنص ساعة ← 60، لا 30.
    final step = roundingMode.stepMinutes;
    var billed = (minutes / step).ceil() * step;
    if (billed < minMinutes) {
      billed = minMinutes;
    }

    final hasFixedPrice =
        fixedMinutes != null && fixedMinutes > 0 && fixedAmount != null;
    var overtimeMinutes = 0;
    var overtimeAmount = 0;
    var isOvertime = false;
    if (hasFixedPrice) {
      // الوقت الإضافي يُحسَب من الدقائق الكاملة بعد المدة المحجوزة،
      // والوقت المتوقف لا يتراكم عليه شيء لأن `elapsed` مستبعد منه.
      overtimeMinutes = elapsed.inMinutes - fixedMinutes;
      if (overtimeMinutes < 0) {
        overtimeMinutes = 0;
      }
      if (overtimeMinutes > 0) {
        isOvertime = true;
        // بلوكات بدأت: دقيقة واحدة زيادة = بلوك كامل.
        final blocks = Money.ceilDiv(overtimeMinutes, 15);
        // سعر البلوك = سعر الساعة ÷ 4، مقربًا لفوق إلى أقرب جنيه.
        final blockPrice =
            Money.ceilDiv(Money.ceilDiv(effectiveHourlyRate, 4), 100) * 100;
        overtimeAmount = blocks * blockPrice;
      }
      // المدة المحاسَب عليها في الثابتة هي الدقائق الفعلية الكاملة —
      // خطوة التقريب لا تؤثر في سعر المدة ولا في بلوكات الزيادة.
      billed = elapsed.inMinutes;
      if (billed < minMinutes) {
        billed = minMinutes;
      }
    }

    int amount;
    if (fixedMinutes != null && fixedAmount != null) {
      // سعر الجلسة الثابتة محدّد مسبقًا ولا يتأثر بمدى الاستخدام،
      // لكنه لا ينزل أبدًا تحت الحد الأدنى (W-07).
      amount = fixedAmount < minAmount ? minAmount : fixedAmount;
    } else {
      amount = Money.ceilDiv(billed * effectiveHourlyRate, 60);
      if (amount < minAmount) {
        amount = minAmount;
      }
    }

    return SessionCharge(
      elapsed: elapsed,
      billedMinutes: billed,
      playAmount: Money.clampAtZero(amount + overtimeAmount),
      basePlayAmount: Money.clampAtZero(amount),
      overtimeMinutes: overtimeMinutes,
      overtimeAmountPiasters: overtimeAmount,
      isOvertime: isOvertime,
    );
  }
}
