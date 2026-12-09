class BreakEven {
  final double monthlyBreakEven; // إيراد شهري للتعادل
  final double hoursPerDay; // ساعات لعب مطلوبة يوميًا
  final double hoursPerDevicePerDay; // متوسط ساعات التشغيل لكل جهاز
  final double targetRevenue;
  final double operatingMargin;
  const BreakEven(this.monthlyBreakEven, this.hoursPerDay, this.hoursPerDevicePerDay, this.targetRevenue, this.operatingMargin);

  /// نتائج تقديرية تعتمد على المدخلات: التعادل = المصروفات الثابتة الشهرية.
  /// الإيراد المستهدف = التعادل + هامش ربح مستهدف. الهامش = (الإيراد المتوقع − التكاليف) ÷ الإيراد المتوقع.
  static BreakEven calc({
    required double fixedMonthly,
    required double hourlyPrice,
    required int devices,
    int daysPerMonth = 30,
    double targetProfitPercent = 20,
    double expectedRevenue = 0,
  }) {
    final be = fixedMonthly;
    final hoursMonth = hourlyPrice <= 0 ? 0.0 : be / hourlyPrice;
    final perDay = hoursMonth / daysPerMonth;
    final perDevice = devices <= 0 ? 0.0 : perDay / devices;
    final target = be * (1 + targetProfitPercent / 100);
    final margin = expectedRevenue <= 0 ? 0.0 : (expectedRevenue - fixedMonthly) / expectedRevenue * 100;
    return BreakEven(be, perDay, perDevice, target, margin);
  }
}
