/// سياسة تقريب مدةSession في الفاتورة.
enum RoundingMode {
  exact('بالدقيقة', 1),
  nearest5('لأقرب 5 دقائق', 5),
  nearest15('لأقرب 15 دقيقة', 15);

  const RoundingMode(this.label, this.stepMinutes);

  final String label;
  final int stepMinutes;

  static RoundingMode fromName(String value) => RoundingMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => RoundingMode.exact,
      );
}
