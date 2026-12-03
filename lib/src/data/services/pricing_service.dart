import '../../core/utils/money.dart';
import '../models/group_play_mode.dart';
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

  /// السعر المطبّق على الجلسة بالأقروش: سعر الوحدة إن وُجد، وإلا السعر الأساسي العام.
  int effectiveHourlyRate({
    required PricingConfig config,
    required SessionType sessionType,
    required RoomClass roomClass,
    int? partitionHourlyRate,
    int players = 1,
  }) {
    final hasOwnRate = partitionHourlyRate != null && partitionHourlyRate > 0;
    int base;
    if (hasOwnRate) {
      base = partitionHourlyRate;
    } else if (sessionType == SessionType.vip || roomClass == RoomClass.vip) {
      base = Money.ceilMul(config.baseHourlyRate, config.vipMultiplier);
    } else {
      base = config.baseHourlyRate;
    }

    final extraPlayers = players > 1 ? players - 1 : 0;
    if (extraPlayers == 0) {
      return base;
    }

    switch (config.groupPlayMode) {
      case GroupPlayMode.none:
        break;
      case GroupPlayMode.fixedAmount:
        base += config.groupPlayAmount * extraPlayers;
        break;
      case GroupPlayMode.percent:
        base += Money.ceilMul(
          base,
          config.groupPlayPercent / 100 * extraPlayers,
        );
        break;
      case GroupPlayMode.independentRate:
        base += config.groupPlayHourlyRate * extraPlayers;
        break;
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
    int billed;
    switch (roundingMode) {
      case RoundingMode.exact:
        billed = minutes.ceil();
        break;
      case RoundingMode.nearest5:
        // التقريب دائمًا لفوق إلى أقرب خطوة (W-07): 6 دقائق ← 10، لا 5.
        billed = (minutes / 5).ceil() * 5;
        break;
      case RoundingMode.nearest15:
        billed = (minutes / 15).ceil() * 15;
        break;
    }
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
