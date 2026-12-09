import 'dart:convert';

/// سياسة الحساب كما يضبطها الأدمن (القسم 7.3). تُحفظ نسخة منها داخل كل جلسة (Price Snapshot).
class PricingPolicy {
  final String rounding; // minute | 5 | 15
  final int minMinutes;
  final double minAmount;
  final String groupMode; // none | fixed | percent
  final double groupValue;

  const PricingPolicy({
    this.rounding = 'minute',
    this.minMinutes = 0,
    this.minAmount = 0,
    this.groupMode = 'none',
    this.groupValue = 0,
  });

  Map<String, Object?> toJson() => {
        'rounding': rounding,
        'minMinutes': minMinutes,
        'minAmount': minAmount,
        'groupMode': groupMode,
        'groupValue': groupValue,
      };

  String encode() => jsonEncode(toJson());

  factory PricingPolicy.decode(String s) {
    final m = jsonDecode(s) as Map<String, dynamic>;
    return PricingPolicy(
      rounding: (m['rounding'] ?? 'minute') as String,
      minMinutes: ((m['minMinutes'] ?? 0) as num).toInt(),
      minAmount: ((m['minAmount'] ?? 0) as num).toDouble(),
      groupMode: (m['groupMode'] ?? 'none') as String,
      groupValue: ((m['groupValue'] ?? 0) as num).toDouble(),
    );
  }
}

class Pricing {
  /// الحد الأقصى لعدد اللاعبين في الجلسة الواحدة (قرار المالك).
  static const maxPlayers = 4;

  /// 1–2 لاعب = Single (سعر عادي)، 3–4 لاعبين = Multi (سعر جماعي).
  static bool isMultiPlayers(int players) => players >= 3;

  /// نوع اللعب حسب عدد اللاعبين: 'single' أو 'multi'.
  static String playKind(int players) => isMultiPlayers(players) ? 'multi' : 'single';
  /// سعر الساعة الفعلي بعد إضافة اللعب الجماعي.
  static double effectiveHourly(double base, int players, PricingPolicy p) {
    if (players <= 1) return base;
    final extra = players - 1;
    switch (p.groupMode) {
      case 'fixed':
        return base + p.groupValue * extra;
      case 'percent':
        return base * (1 + p.groupValue / 100 * extra);
      default:
        return base;
    }
  }

  /// الدقائق المحسوبة بعد التقريب والحد الأدنى.
  static int billedMinutes(int elapsedSeconds, PricingPolicy p) {
    var minutes = (elapsedSeconds / 60).ceil();
    final step = p.rounding == '5' ? 5 : (p.rounding == '15' ? 15 : 1);
    if (step > 1) minutes = (minutes / step).ceil() * step;
    if (minutes < p.minMinutes) minutes = p.minMinutes;
    return minutes;
  }

  /// المبلغ الأساسي = الدقائق ÷ 60 × سعر الساعة (مع الحد الأدنى للمبلغ).
  static double playAmount(int billedMinutes, double hourly, PricingPolicy p) {
    var a = billedMinutes / 60 * hourly;
    if (a < p.minAmount) a = p.minAmount;
    return (a * 100).roundToDouble() / 100;
  }

  // ===== الوقت الإضافي للجلسات محددة المدة (v1.3.3، القسم 7.3) =====
  /// عدد بلوكات الـ 15 دقيقة المبدوءة في الوقت الإضافي: أي دقيقة زيادة
  /// تفتح بلوكًا كاملًا (1–15 دقيقة = بلوك واحد، 16–30 = بلوكان).
  static int overtimeBlocks(int overtimeMinutes) =>
      overtimeMinutes <= 0 ? 0 : (overtimeMinutes + 14) ~/ 15;

  /// سعر بلوك الـ 15 دقيقة بالقروش: ربع سعر الساعة، مرفوعًا لأقرب جنيه.
  /// الحساب كله بالقروش الصحيحة — لا كسور ولا تقريب عشري.
  static int overtimeBlockPiasters(double hourlyEgp) {
    final hourlyPiasters = (hourlyEgp * 100).round();
    final block = (hourlyPiasters + 3) ~/ 4; // قسمة سقفية على 4
    return ((block + 99) ~/ 100) * 100; // سقف لأقرب 100 قرش (جنيه)
  }

  /// مبلغ الوقت الإضافي بالقروش: بلوكات × سعر البلوك.
  static int overtimePiasters({required int overtimeMinutes, required double hourlyEgp}) =>
      overtimeBlocks(overtimeMinutes) * overtimeBlockPiasters(hourlyEgp);

  /// مبلغ الوقت الإضافي بالجنيه.
  static double overtimeAmount({required int overtimeMinutes, required double hourlyEgp}) =>
      overtimePiasters(overtimeMinutes: overtimeMinutes, hourlyEgp: hourlyEgp) / 100;

  /// إجمالي الفاتورة = الأساسي + المنتجات − الخصم (لا يقل عن صفر).
  static double invoiceTotal(double play, double items, double discount) {
    final t = play + items - discount;
    return ((t < 0 ? 0 : t) * 100).roundToDouble() / 100;
  }

  /// ثواني اللعب الفعلية مع استبعاد فترات الإيقاف المؤقت.
  static int elapsedSeconds({
    required int startMs,
    int? endMs,
    required int nowMs,
    int pausedTotalMs = 0,
    int? pausedAtMs,
  }) {
    final end = endMs ?? nowMs;
    var ms = end - startMs - pausedTotalMs;
    if (pausedAtMs != null && endMs == null) ms -= (nowMs - pausedAtMs);
    return ms <= 0 ? 0 : ms ~/ 1000;
  }
}
