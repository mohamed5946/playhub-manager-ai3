/// حالة الجلسة داخل النظام.
enum SessionStatus {
  running('شغالة'),
  paused('متوقفة'),
  ended('منتهية');

  const SessionStatus(this.label);

  final String label;

  static SessionStatus fromName(String value) =>
      SessionStatus.values.firstWhere(
        (status) => status.name == value,
        orElse: () => SessionStatus.running,
      );
}
