import '../../core/utils/money.dart';
import '../models/app_settings.dart';

/// خصم الولاء — حساب كود فقط، أقروش صحيحة، تقريب لفوق.
///
/// القاعدة (المعتمدة): الخصم على مبلغ اللعب — السعر الأساسي +
/// الوقت الإضافي المحصَّل. الطلبات لا تُخصم إلا في نطاق «إجمالي».
/// - النطاق «لعب»: أساس الخصم = السعر الأساسي + الوقت الإضافي.
/// - النطاق «إجمالي»: أساس الخصم = السعر الأساسي + الوقت الإضافي
///   + الطلبات.
/// الوقت الإضافي المعفى لا يدخل الأساس أبدًا (لأنه غير محصَّل أصلًا) —
/// المتصل يمرّر 0 عند الإعفاء.
class LoyaltyService {
  const LoyaltyService();

  /// خصم الولاء بالأقروش — 0 لو بلا عميل أو النسبة 0.
  int discountFor({
    required int basePlayAmount,
    required int overtimeAmount,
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
      LoyaltyDiscountScope.play => basePlayAmount + overtimeAmount,
      LoyaltyDiscountScope.total =>
        basePlayAmount + overtimeAmount + extrasAmount,
    };
    if (base <= 0) {
      return 0;
    }
    final discount = Money.ceilDiv(base * clampedPercent, 100);
    return discount > base ? base : discount;
  }
}
