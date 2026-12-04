import '../../core/utils/money.dart';
import '../models/app_settings.dart';

/// خصم الولاء — حساب كود فقط، أقروش صحيحة، تقريب لفوق.
///
/// القاعدة (المعتمدة): الخصم على سعر اللعب الأساسي فقط، والوقت
/// الإضافي لا يُخصم أبدًا.
/// - النطاق «لعب»: أساس الخصم = السعر الأساسي وحده.
/// - النطاق «إجمالي»: أساس الخصم = السعر الأساسي + الطلبات —
///   الوقت الإضافي خارج الأساس في الحالتين، لأنه زيادة على
///   المدة المحجوزة لا جزء من سعرها.
class LoyaltyService {
  const LoyaltyService();

  /// خصم الولاء بالأقروش — 0 لو بلا عميل أو النسبة 0.
  int discountFor({
    required int basePlayAmount,
    required int extrasAmount,
    required int percent,
    required LoyaltyDiscountScope scope,
    required bool hasCustomer,
  }) {
    if (!hasCustomer || percent <= 0) {
      return 0;
    }
    final clampedPercent = percent > 100 ? 100 : percent;
    final base = switch (scope) {
      LoyaltyDiscountScope.play => basePlayAmount,
      LoyaltyDiscountScope.total => basePlayAmount + extrasAmount,
    };
    if (base <= 0) {
      return 0;
    }
    final discount = Money.ceilDiv(base * clampedPercent, 100);
    return discount > base ? base : discount;
  }
}
