import '../data/audit.dart';
import '../data/database.dart';
import '../data/settings.dart';

class PartitionRepo {
  static Future<List<Map<String, Object?>>> all({bool includeArchived = false}) => AppDb.db.query(
        'partitions',
        where: includeArchived ? null : 'archived = 0',
        orderBy: 'sort_order, id',
      );

  static Future<Map<String, Object?>?> byId(int id) async {
    final r = await AppDb.db.query('partitions', where: 'id = ?', whereArgs: [id], limit: 1);
    return r.isEmpty ? null : r.first;
  }

  /// سعر الساعة المرجعي للوحدة: سعرها الخاص أو السعر الفردي الأساسي العام.
  static double hourlyOf(Map<String, Object?> p) {
    final v = p['hourly_price'];
    return v == null ? Settings.getD('base_hourly') : (v as num).toDouble();
  }

  static Future<int> nextNumber() async {
    final r = await AppDb.db.rawQuery('SELECT COUNT(*) c FROM partitions');
    return ((r.first['c'] as int)) + 1;
  }

  /// الإعداد الأول: إنشاء العدد المحدد دفعة واحدة (Partition 1..N، كلها PS4).
  static Future<void> createInitial(int count) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final b = AppDb.db.batch();
    for (var i = 1; i <= count; i++) {
      b.insert('partitions', {
        'name': 'Partition $i',
        'device_type': 'PS4',
        'room_class': 'normal',
        'status': 'available',
        'sort_order': i,
        'created_at': now,
      });
    }
    await b.commit(noResult: true);
    await Audit.log('إنشاء الـ Partitions الابتدائية', entity: 'partitions', after: {'count': count});
  }

  static Future<int> create({
    required String name,
    String deviceType = 'PS4',
    String? model,
    double? hourly,
    String roomClass = 'normal',
    String status = 'available',
    String? notes,
  }) async {
    final n = await nextNumber();
    final id = await AppDb.db.insert('partitions', {
      'name': name,
      'device_type': deviceType,
      'device_model': model,
      'hourly_price': hourly,
      'room_class': roomClass,
      'status': status,
      'notes': notes,
      'sort_order': n,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    await Audit.log('إضافة Partition', entity: 'partition:$id', after: {
      'name': name,
      'type': deviceType,
      'hourly': hourly,
      'class': roomClass,
    });
    return id;
  }

  static Future<void> update(int id, Map<String, Object?> values) async {
    final before = await byId(id);
    await AppDb.db.update('partitions', values, where: 'id = ?', whereArgs: [id]);
    await Audit.log('تعديل Partition', entity: 'partition:$id', before: before, after: values);
  }

  static Future<bool> hasOpenSession(int id) async {
    final r = await AppDb.db.rawQuery(
        "SELECT COUNT(*) c FROM sessions WHERE partition_id = ? AND status IN ('active','paused','ended')", [id]);
    return (r.first['c'] as int) > 0;
  }

  static Future<bool> hasHistory(int id) async {
    final s = await AppDb.db.rawQuery('SELECT COUNT(*) c FROM sessions WHERE partition_id = ?', [id]);
    final m = await AppDb.db.rawQuery('SELECT COUNT(*) c FROM maintenance WHERE partition_id = ?', [id]);
    return (s.first['c'] as int) + (m.first['c'] as int) > 0;
  }

  /// تعطيل / إعادة تفعيل. التعطيل يمنع فتح جلسات جديدة فورًا ولا يمس السجل.
  static Future<void> setDisabled(int id, bool disabled) async {
    if (disabled && await hasOpenSession(id)) {
      throw Exception('لا يمكن تعطيل وحدة عليها جلسة نشطة — أنهِ الجلسة وسوِّ فاتورتها أولًا');
    }
    await update(id, {'status': disabled ? 'disabled' : 'available'});
  }

  /// نتيجة الحذف: 'deleted' أو 'archived'. يمنع الحذف إن كان عليها جلسة نشطة.
  static Future<String> deleteOrArchive(int id) async {
    if (await hasOpenSession(id)) {
      throw Exception('لا يمكن حذف Partition عليه جلسة نشطة — أنهِ الجلسة وسوِّ فاتورتها أولًا');
    }
    final p = await byId(id);
    if (await hasHistory(id)) {
      await AppDb.db.update('partitions', {'archived': 1, 'status': 'disabled'}, where: 'id = ?', whereArgs: [id]);
      await Audit.log('أرشفة Partition', entity: 'partition:$id', before: p);
      return 'archived';
    }
    await AppDb.db.delete('controllers', where: 'partition_id = ?', whereArgs: [id]);
    await AppDb.db.delete('partitions', where: 'id = ?', whereArgs: [id]);
    await Audit.log('حذف Partition نهائيًا', entity: 'partition:$id', before: p);
    return 'deleted';
  }
}
