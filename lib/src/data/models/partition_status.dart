/// حالة جهاز الـ Partition كما تظهر في الشبكة وفي شاشة الجهاز.
enum PartitionStatus {
  available('متاح', 'جاهز لبدء جلسة جديدة'),
  running('يعمل', 'عليه جلسة نشطة الآن'),
  paused('متوقف مؤقتًا', 'جلسة موقوفة حسب سياسة المحل'),
  maintenance('صيانة', 'خارج الخدمة للصيانة — لا تُفتح عليه جلسة'),
  disabled('معطّل', 'موقوف من الأدمن — لا يظهر كخيار للبيع');

  const PartitionStatus(this.label, this.description);

  final String label;
  final String description;

  static PartitionStatus fromName(String value) =>
      PartitionStatus.values.firstWhere(
        (status) => status.name == value,
        orElse: () => PartitionStatus.available,
      );
}
