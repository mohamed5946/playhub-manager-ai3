import 'group_play_mode.dart';
import 'rounding_mode.dart';

/// قواعد التسعير العامة — يحددها الأدمن ويؤثر على الجلسات الجديدة فقط.
/// الأسعار بالأقروش، والمعاملات النسبية أعداد عشرية.
class PricingConfig {
  const PricingConfig({
    required this.baseHourlyRate,
    required this.roundingMode,
    required this.minMinutes,
    required this.minAmount,
    required this.vipMultiplier,
    required this.groupPlayMode,
    required this.groupPlayAmount,
    required this.groupPlayPercent,
    required this.groupPlayHourlyRate,
  });

  /// السعر الفردي الأساسي بالأقروش لكل ساعة.
  final int baseHourlyRate;

  final RoundingMode roundingMode;

  /// أقل مدة بالدقائق تُحتسب في الفاتورة.
  final int minMinutes;

  /// أقل مبلغ بالأقروش.
  final int minAmount;

  /// معامل سعر VIP.
  final double vipMultiplier;

  final GroupPlayMode groupPlayMode;

  /// مبلغ إضافي ثابت لكل لاعب (بالأقروش لكل ساعة).
  final int groupPlayAmount;

  /// نسبة إضافية لكل لاعب.
  final double groupPlayPercent;

  /// سعر ساعة مستقل لكل لاعب إضافي (بالأقروش).
  final int groupPlayHourlyRate;

  static const PricingConfig empty = PricingConfig(
    baseHourlyRate: 0,
    roundingMode: RoundingMode.exact,
    minMinutes: 0,
    minAmount: 0,
    vipMultiplier: 1.5,
    groupPlayMode: GroupPlayMode.none,
    groupPlayAmount: 0,
    groupPlayPercent: 0,
    groupPlayHourlyRate: 0,
  );

  PricingConfig copyWith({
    int? baseHourlyRate,
    RoundingMode? roundingMode,
    int? minMinutes,
    int? minAmount,
    double? vipMultiplier,
    GroupPlayMode? groupPlayMode,
    int? groupPlayAmount,
    double? groupPlayPercent,
    int? groupPlayHourlyRate,
  }) =>
      PricingConfig(
        baseHourlyRate: baseHourlyRate ?? this.baseHourlyRate,
        roundingMode: roundingMode ?? this.roundingMode,
        minMinutes: minMinutes ?? this.minMinutes,
        minAmount: minAmount ?? this.minAmount,
        vipMultiplier: vipMultiplier ?? this.vipMultiplier,
        groupPlayMode: groupPlayMode ?? this.groupPlayMode,
        groupPlayAmount: groupPlayAmount ?? this.groupPlayAmount,
        groupPlayPercent: groupPlayPercent ?? this.groupPlayPercent,
        groupPlayHourlyRate: groupPlayHourlyRate ?? this.groupPlayHourlyRate,
      );

  factory PricingConfig.fromMap(Map<String, Object?> map) => PricingConfig(
        baseHourlyRate: map['base_hourly_rate'] as int,
        roundingMode:
            RoundingMode.fromName(map['rounding_mode'] as String? ?? 'exact'),
        minMinutes: (map['min_minutes'] as int? ?? 0),
        minAmount: map['min_amount'] as int? ?? 0,
        vipMultiplier: (map['vip_multiplier'] as num? ?? 1.5).toDouble(),
        groupPlayMode:
            GroupPlayMode.fromName(map['group_play_mode'] as String? ?? 'none'),
        groupPlayAmount: map['group_play_amount'] as int? ?? 0,
        groupPlayPercent: (map['group_play_percent'] as num? ?? 0).toDouble(),
        groupPlayHourlyRate: map['group_play_hourly_rate'] as int? ?? 0,
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': 1,
        'base_hourly_rate': baseHourlyRate,
        'rounding_mode': roundingMode.name,
        'min_minutes': minMinutes,
        'min_amount': minAmount,
        'vip_multiplier': vipMultiplier,
        'group_play_mode': groupPlayMode.name,
        'group_play_amount': groupPlayAmount,
        'group_play_percent': groupPlayPercent,
        'group_play_hourly_rate': groupPlayHourlyRate,
      };
}
