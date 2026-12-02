/// مستوى السجل التشخيصي الداخلي.
enum DiagnosticsLevel {
  info('معلومة'),
  warning('تحذير'),
  error('خطأ');

  const DiagnosticsLevel(this.label);

  final String label;

  static DiagnosticsLevel fromName(String value) =>
      DiagnosticsLevel.values.firstWhere(
        (level) => level.name == value,
        orElse: () => DiagnosticsLevel.info,
      );
}

/// مدخل في سجل التشخيص الداخلي — سبب الفشل بدقّة ودون بيانات حساسة.
class DiagnosticsEntry {
  const DiagnosticsEntry({
    required this.id,
    required this.level,
    required this.category,
    required this.message,
    required this.createdAt,
    this.details,
  });

  final int id;
  final DiagnosticsLevel level;
  final String category;
  final String message;
  final String? details;
  final DateTime createdAt;

  factory DiagnosticsEntry.fromMap(Map<String, Object?> map) =>
      DiagnosticsEntry(
        id: map['id'] as int,
        level: DiagnosticsLevel.fromName(map['level'] as String),
        category: map['category'] as String,
        message: map['message'] as String,
        details: map['details'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'level': level.name,
        'category': category,
        'message': message,
        'details': details,
        'created_at': createdAt.toIso8601String(),
      };
}
