/// مدخل في سجل التدقيق — يفعلها، متى، وقبل/بعد.
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.actor,
    required this.createdAt,
    this.entityType,
    this.entityId,
    this.details,
  });

  final int id;
  final String action;
  final String? entityType;
  final int? entityId;
  final String actor;
  final String? details;
  final DateTime createdAt;

  factory AuditEntry.fromMap(Map<String, Object?> map) => AuditEntry(
        id: map['id'] as int,
        action: map['action'] as String,
        entityType: map['entity_type'] as String?,
        entityId: map['entity_id'] as int?,
        actor: map['actor'] as String? ?? 'النظام',
        details: map['details'] as String?,
        createdAt: DateTime.parse(map['created_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'action': action,
        'entity_type': entityType,
        'entity_id': entityId,
        'actor': actor,
        'details': details,
        'created_at': createdAt.toIso8601String(),
      };
}
