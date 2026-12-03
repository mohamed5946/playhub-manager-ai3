import 'dart:convert';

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
    this.actorUserId,
    this.beforeJson,
    this.afterJson,
  });

  final int id;
  final String action;
  final String? entityType;
  final int? entityId;
  final String actor;

  /// معرّف الفاعل — null للصفوف القديمة (قبل v4) وللاستثناءات النظامية
  /// (محاولة دخول باسم غير موجود، الإعداد الأولي).
  final int? actorUserId;

  final String? details;

  /// قبل/بعد التعديل كـ JSON — الحقول المتغيرة فقط، بلا أسرار أبدًا.
  final Map<String, Object?>? beforeJson;
  final Map<String, Object?>? afterJson;

  final DateTime createdAt;

  factory AuditEntry.fromMap(Map<String, Object?> map) => AuditEntry(
        id: map['id'] as int,
        action: map['action'] as String,
        entityType: map['entity_type'] as String?,
        entityId: map['entity_id'] as int?,
        actor: map['actor'] as String? ?? 'النظام',
        actorUserId: map['actor_user_id'] as int?,
        details: map['details'] as String?,
        beforeJson: _decodeJson(map['before_json'] as String?),
        afterJson: _decodeJson(map['after_json'] as String?),
        createdAt: DateTime.parse(map['created_at'] as String),
      );

  static Map<String, Object?>? _decodeJson(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, Object?>) {
      return decoded;
    }
    return null;
  }

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'action': action,
        'entity_type': entityType,
        'entity_id': entityId,
        'actor': actor,
        'actor_user_id': actorUserId,
        'details': details,
        'before_json':
            beforeJson == null ? null : jsonEncode(beforeJson),
        'after_json': afterJson == null ? null : jsonEncode(afterJson),
        'created_at': createdAt.toIso8601String(),
      };
}
