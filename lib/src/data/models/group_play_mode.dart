/// قاعدة اللعب الجماعي — يحددها الأدمن في تبويب أسعار اللعب.
enum GroupPlayMode {
  none('بدون زيادة'),
  fixedAmount('مبلغ ثابت لكل لاعب إضافي'),
  percent('نسبة من السعر الفردي'),
  independentRate('سعر ساعة مستقل لكل عدد لاعبين');

  const GroupPlayMode(this.label);

  final String label;

  static GroupPlayMode fromName(String value) =>
      GroupPlayMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => GroupPlayMode.none,
      );
}
