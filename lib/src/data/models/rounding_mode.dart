/// سياسة تقريب مدة الجلسة في الفاتورة — التقريب دائمًا لفوق.
enum RoundingMode {
  perMinute('بالدقيقة', 1),
  perHalfHour('بالنص ساعة', 30),
  perHour('بالساعة', 60);

  const RoundingMode(this.label, this.stepMinutes);

  final String label;
  final int stepMinutes;

  static RoundingMode fromName(String value) {
    switch (value) {
      case 'perMinute':
        return RoundingMode.perMinute;
      case 'perHalfHour':
        return RoundingMode.perHalfHour;
      case 'perHour':
        return RoundingMode.perHour;
      // أسماء قديمة من إصدارات سابقة — تُقرأ بالدقيقة (خطوة 1)
      // حتى لا تتغيّر فاتورة أي محل بعد الترقية.
      case 'exact':
      case 'nearest5':
      case 'nearest15':
        return RoundingMode.perMinute;
      default:
        return RoundingMode.perMinute;
    }
  }
}
