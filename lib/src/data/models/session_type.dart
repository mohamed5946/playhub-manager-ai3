/// أنواع الجلسات المدعومة فعليًا في هذه النسخة.
enum SessionType {
  payAsYouPlay('Pay As You Play', 'حساب مفتوح بالمدة الفعلية حتى الإنهاء'),
  fixed('Fixed', 'مدة محددة مسبقًا بسعرها'),
  vip('VIP', 'تسعير وخدمة VIP حسب إعدادات الأدمن');

  const SessionType(this.label, this.description);

  final String label;
  final String description;

  static SessionType fromName(String value) => SessionType.values.firstWhere(
        (type) => type.name == value,
        orElse: () => SessionType.payAsYouPlay,
      );
}
