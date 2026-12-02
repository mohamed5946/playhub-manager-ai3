import 'partition_status.dart';
import 'room_class.dart';

/// غرفة واحدة بجهاز PlayStation واحد — وحدة تشغيل واحدة (SRS 5.4).
class Partition {
  const Partition({
    required this.id,
    required this.name,
    required this.deviceType,
    required this.roomClass,
    required this.status,
    required this.createdAt,
    this.deviceModel,
    this.hourlyRate,
    this.notes,
    this.archived = false,
    this.updatedAt,
  });

  final int id;
  final String name;
  final String deviceType;
  final String? deviceModel;

  /// السعر الخاص بالوحدة بالأقروش — يرث السعر العام إن لم يُحدَّد.
  final int? hourlyRate;

  final RoomClass roomClass;
  final PartitionStatus status;
  final String? notes;
  final bool archived;
  final DateTime createdAt;
  final DateTime? updatedAt;

  /// السعر الخاص بالوحدة إن حُدد، وإلا يرث السعر الفردي الأساسي.
  bool get hasOwnRate => hourlyRate != null && hourlyRate! > 0;

  factory Partition.fromMap(Map<String, Object?> map) => Partition(
        id: map['id'] as int,
        name: map['name'] as String,
        deviceType: (map['device_type'] as String?) ?? 'PS4',
        deviceModel: map['device_model'] as String?,
        hourlyRate: map['hourly_rate'] as int?,
        roomClass:
            RoomClass.fromName(map['room_class'] as String? ?? 'standard'),
        status:
            PartitionStatus.fromName(map['status'] as String? ?? 'available'),
        notes: map['notes'] as String?,
        archived: (map['archived'] as int? ?? 0) == 1,
        createdAt: DateTime.parse(map['created_at'] as String),
        updatedAt: map['updated_at'] == null
            ? null
            : DateTime.parse(map['updated_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'name': name,
        'device_type': deviceType,
        'device_model': deviceModel,
        'hourly_rate': hourlyRate,
        'room_class': roomClass.name,
        'status': status.name,
        'notes': notes,
        'archived': archived ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt?.toIso8601String(),
      };
}
