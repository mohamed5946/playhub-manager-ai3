import '../data/audit.dart';
import '../data/database.dart';

class MaintenanceRepo {
  static int _now() => DateTime.now().millisecondsSinceEpoch;

  static Future<List<Map<String, Object?>>> tickets({bool onlyOpen = false}) => AppDb.db.rawQuery('''
      SELECT m.*, p.name AS partition_name, c.code AS controller_code
      FROM maintenance m
      LEFT JOIN partitions p ON p.id = m.partition_id
      LEFT JOIN controllers c ON c.id = m.controller_id
      ${onlyOpen ? "WHERE m.status = 'open'" : ''}
      ORDER BY m.opened_at DESC LIMIT 300''');

  /// فتح تذكرة عطل. إن كانت على جهاز، يُوضع الجهاز في الصيانة فلا تُفتح عليه جلسات.
  static Future<void> open({
    int? partitionId,
    int? controllerId,
    required String kind,
    String? description,
    String? technician,
    bool putInMaintenance = true,
  }) async {
    await AppDb.db.transaction((t) async {
      await t.insert('maintenance', {
        'partition_id': partitionId,
        'controller_id': controllerId,
        'kind': kind,
        'description': description,
        'technician': technician,
        'status': 'open',
        'opened_at': _now(),
      });
      if (partitionId != null && putInMaintenance) {
        final open = await t.rawQuery(
            "SELECT COUNT(*) c FROM sessions WHERE partition_id = ? AND status IN ('active','paused','ended')", [partitionId]);
        if ((open.first['c'] as int) > 0) {
          throw Exception('على الوحدة جلسة قائمة — أنهِها وسوِّ فاتورتها قبل نقلها للصيانة');
        }
        await t.update('partitions', {'status': 'maintenance'}, where: "id = ? AND status != 'disabled'", whereArgs: [partitionId]);
      }
      if (controllerId != null) {
        await t.update('controllers', {'status': 'faulty'}, where: 'id = ?', whereArgs: [controllerId]);
      }
    });
    await Audit.log('فتح تذكرة صيانة', entity: 'maintenance', after: {'partition': partitionId, 'kind': kind});
  }

  static Future<void> close(int ticketId, double cost) async {
    await AppDb.db.transaction((t) async {
      final r = await t.query('maintenance', where: 'id = ?', whereArgs: [ticketId], limit: 1);
      if (r.isEmpty) return;
      final m = r.first;
      await t.update('maintenance', {'status': 'closed', 'cost': cost, 'closed_at': _now()},
          where: 'id = ?', whereArgs: [ticketId]);
      final pid = m['partition_id'];
      if (pid != null) {
        final others = await t.rawQuery(
            "SELECT COUNT(*) c FROM maintenance WHERE partition_id = ? AND status = 'open' AND id != ?", [pid, ticketId]);
        if ((others.first['c'] as int) == 0) {
          await t.update('partitions', {'status': 'available'}, where: "id = ? AND status = 'maintenance'", whereArgs: [pid]);
        }
      }
      if (m['controller_id'] != null) {
        await t.update('controllers', {'status': 'ok'}, where: 'id = ?', whereArgs: [m['controller_id']]);
      }
    });
    await Audit.log('إغلاق تذكرة صيانة', entity: 'maintenance:$ticketId', after: {'cost': cost});
  }

  // ===== الدراعات =====
  static Future<List<Map<String, Object?>>> controllers() => AppDb.db.rawQuery('''
      SELECT c.*, p.name AS partition_name FROM controllers c LEFT JOIN partitions p ON p.id = c.partition_id ORDER BY c.code''');

  static Future<void> addController(String code, int? partitionId, String? notes) =>
      AppDb.db.insert('controllers', {'code': code, 'partition_id': partitionId, 'status': 'ok', 'notes': notes});

  static Future<double> costBetween(int fromMs, int toMs) async {
    final r = await AppDb.db.rawQuery(
        "SELECT IFNULL(SUM(cost),0) c FROM maintenance WHERE closed_at BETWEEN ? AND ?", [fromMs, toMs]);
    return (r.first['c'] as num).toDouble();
  }
}
