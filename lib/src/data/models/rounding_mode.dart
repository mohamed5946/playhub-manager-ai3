/// سياسة تقريب مدةSession في الفاتورة — التقريب دائمًا لفوق.
enum RoundingMode {
  exact('بالدقيقة', 1),
  nearest5('لأعلى 5 دقائق', 5),
  nearest15('لأعلى 15 دقيقة', 15);

  const RoundingMode(this.label, this.stepMinutes);

  final String label;
  final int stepMinutes;

  static RoundingMode fromName(String value) => RoundingMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => RoundingMode.exact,
      );
}
