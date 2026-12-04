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
    this.fixedTimeEnded = false,
  });

  /// المدة الفعلية منذ بدء الجلسة حتى الآن.
  final Duration elapsed;

  /// الدقائق التي تُحتسب في الفاتورة بعد التقريب.
  final int billedMinutes;

  /// مبلغ اللعب المستحق بالأقروش.
  final int playAmount;

  /// انتهت المدة المحددة للجلسة الثابتة — الحساب لا يكمل بعدها.
  final bool fixedTimeEnded;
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
  /// الجلسة الثابتة (ثابتة المدة): الحساب يقف عند `fixedMinutes` ولا يكمل
  /// بالساعة بعدها، ويظل سعرها هو `fixedAmount` مهما تجاوزت المدة.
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

    var fixedTimeEnded = false;
    if (fixedMinutes != null && fixedMinutes > 0) {
      // انتهت المدة المحددة: يتوقف العدّاد عند هذا الحد ولا يُحسب ما بعده.
      fixedTimeEnded = elapsed.inSeconds >= fixedMinutes * 60;
      if (billed > fixedMinutes) {
        billed = fixedMinutes;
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
      playAmount: Money.clampAtZero(amount),
      fixedTimeEnded: fixedTimeEnded,
    );
  }
}
