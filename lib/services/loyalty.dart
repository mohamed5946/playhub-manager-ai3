import '../data/settings.dart';

/// تحويل نقاط الولاء إلى جنيه — حساب صحيح بالقروش فقط.
/// القاعدة يضبطها الأدمن في الإعدادات: كل X نقطة = Y جنيه
/// (المفاتيح loyalty_redeem_points / loyalty_redeem_egp).
class Loyalty {
  /// قيمة النقاط بالجنيه — تُحسب للأسفل لأقرب قرش (العميل لا يأخذ أكثر مما يستحق).
  static double pointsValue(int points) {
    final need = Settings.getI('loyalty_redeem_points');
    final egp = Settings.getD('loyalty_redeem_egp');
    if (need <= 0 || egp <= 0 || points <= 0) return 0;
    final piasters = (points * (egp * 100).round()) ~/ need;
    return piasters / 100;
  }

  /// النقاط اللازمة لتغطية مبلغ بالجنيه — تُحسب للأعلى (المحل لا يخسر قرشًا).
  static int pointsNeeded(double amountEgp) {
    final need = Settings.getI('loyalty_redeem_points');
    final egp = Settings.getD('loyalty_redeem_egp');
    if (need <= 0 || egp <= 0 || amountEgp <= 0) return 0;
    final amountPiasters = (amountEgp * 100).round();
    final egpPiasters = (egp * 100).round();
    return (amountPiasters * need + egpPiasters - 1) ~/ egpPiasters;
  }

  /// هل الدفع بالنقاط متاح أصلًا (القاعدة مضبوطة بقيم صحيحة)؟
  static bool get enabled {
    final need = Settings.getI('loyalty_redeem_points');
    final egp = Settings.getD('loyalty_redeem_egp');
    return need > 0 && egp > 0;
  }

  /// نص القاعدة للعرض، مثال: "كل 100 نقطة = 10 ج.م".
  static String get ruleText {
    if (!enabled) return 'قاعدة استبدال النقاط غير مضبوطة';
    return 'كل ${Settings.getI('loyalty_redeem_points')} نقطة = ${Settings.getD('loyalty_redeem_egp')} ج.م';
  }
}
