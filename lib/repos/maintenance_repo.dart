import 'dart:convert';

import '../data/audit.dart';
import '../data/database.dart';
import 'shift_repo.dart';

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

  /// إغلاق تذكرة صيانة (v1.3.6): تكلفة الإصلاح تُخصم من الخزنة دائمًا —
  /// على الوردية المفتوحة إن وُجدت، وإلا على الخزنة الثابتة مباشرة؛ فلا
  /// تضيع التكلفة أبدًا لمجرد إغلاق الوردية أولًا.
  static Future<void> close(int ticketId, double cost, {required int userId}) async {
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
    if (cost > 0) {
      await ShiftRepo.recordMovement(
        kind: 'expense',
        amount: cost,
        userId: userId,
        note: 'تكلفة إصلاح تذكرة صيانة #$ticketId',
      );
    }
    await Audit.log('إغلاق تذكرة صيانة', entity: 'maintenance:$ticketId', after: {'cost': cost});
  }

  // ===== الدراعات =====
  /// كل الدراعات مرتّبة برقمها عدديًا («2» قبل «10»).
  /// الترتيب مضمون هنا في Dart أيضًا، لا في SQL وحده: لقطة v1.3.1 أظهرت
  /// الجدول بترتيب نصي (1، 10، 2، 3) رغم ORDER BY، فالفرز النهائي هنا.
  static Future<List<Map<String, Object?>>> controllers() async {
    final rows = await AppDb.db.rawQuery('''
      SELECT c.*, p.name AS partition_name FROM controllers c LEFT JOIN partitions p ON p.id = c.partition_id ORDER BY CAST(c.code AS INTEGER), c.code''');
    // نتائج sqflite للقراءة فقط — ننسخ قبل الفرز.
    final list = [...rows];
    list.sort((a, b) => _codeCompare(a['code'], b['code']));
    return list;
  }

  static Future<void> addController(String code, int? partitionId, String? notes) =>
      AppDb.db.insert('controllers', {'code': code, 'partition_id': partitionId, 'status': 'ok', 'notes': notes});

  // ===== أيدي التحكم — التعيين والاستبدال (v1.3.1) =====

  /// تسمية رسمية موحّدة: «يد التحكم 1».
  static String controllerLabel(Object? code) => 'يد التحكم $code';

  /// ترتيب رقمي للأكواد («2» قبل «10»).
  static int _codeCompare(Object? a, Object? b) {
    final na = int.tryParse('$a');
    final nb = int.tryParse('$b');
    if (na != null && nb != null) return na.compareTo(nb);
    return '$a'.compareTo('$b');
  }

  /// أرقام تعريف أيدي التحكم المسجّلة على جلسة (JSON)، أو فارغة.
  static List<int> sessionControllerIds(Map<String, Object?> session) {
    final raw = session['controller_ids'];
    if (raw == null || '$raw'.isEmpty) return const [];
    try {
      final decoded = jsonDecode('$raw');
      if (decoded is List) return [for (final v in decoded) (v as num).toInt()];
    } catch (_) {}
    return const [];
  }

  /// أيدي تحكم جلسة: المسجّلة عليها، وإلا المعيّنة للوحدة (بحد أقصى اثنتان).
  static List<Map<String, Object?>> sessionControllers(
      Map<String, Object?> session, int partitionId, List<Map<String, Object?>> all) {
    final ids = sessionControllerIds(session);
    if (ids.isNotEmpty) {
      final byId = {for (final c in all) c['id'] as int: c};
      return [for (final id in ids) if (byId.containsKey(id)) byId[id]!];
    }
    final assigned = [for (final c in all) if (c['partition_id'] == partitionId) c];
    assigned.sort((a, b) => _codeCompare(a['code'], b['code']));
    return assigned.take(2).toList();
  }

  /// الأيدي المعيّنة لوحدة معيّنة (مرتّبة برقمها).
  /// ملاحظة: نتائج sqflite للقراءة فقط (QueryResultSet) — لا يُستدعى ‎.sort()‎
  /// عليها مباشرة، الترتيب في SQL نفسه.
  static Future<List<Map<String, Object?>>> controllersForPartition(int partitionId) async {
    return AppDb.db.query('controllers',
        where: 'partition_id = ?', whereArgs: [partitionId], orderBy: 'CAST(code AS INTEGER), code');
  }

  /// أكبر رقم عددي بين الدراعات (0 إن لم توجد دراعات مرقّمة).
  static Future<int> maxControllerNumber() async {
    final rows = await AppDb.db.query('controllers');
    var max = 0;
    for (final r in rows) {
      final n = int.tryParse('${r['code']}');
      if (n != null && n > max) max = n;
    }
    return max;
  }

  /// الرقم التالي المقترح لدراع جديد (أكبر رقم عددي + 1).
  static Future<int> nextControllerNumber() async => (await maxControllerNumber()) + 1;

  /// ضبط العدد الإجمالي للدراعات المرقّمة (1..N) من الإعدادات (v1.3.1).
  /// الزيادة تُنشئ الدراعات الناقصة مرقّمة دون مساس بالموجودة أو سجلّها.
  /// النقصان آمن: يُمنع إن كان العدد المطلوب أقل من رقم أي دراع محمي —
  /// معيّن لوحدة، أو حالته غير سليمة، أو له سجل صيانة/جلسات. غير ذلك
  /// تُحذف الدراعات المرقّمة غير المحمية فوق العدد الجديد فقط.
  static Future<({int added, int removed})> setControllerCount(int n) async {
    if (n < 1 || n > 99) throw Exception('عدد الدراعات يجب أن يكون بين 1 و 99');
    final all = await AppDb.db.query('controllers');
    final maxCode = await maxControllerNumber();
    if (n == maxCode) return (added: 0, removed: 0);
    if (n > maxCode) {
      final b = AppDb.db.batch();
      for (var code = maxCode + 1; code <= n; code++) {
        b.insert('controllers', {'code': '$code', 'partition_id': null, 'status': 'ok'});
      }
      await b.commit(noResult: true);
      await Audit.log('زيادة عدد الدراعات', entity: 'controllers', after: {'count': n});
      return (added: n - maxCode, removed: 0);
    }
    final protectedIds = <int>{};
    final ticketRows = await AppDb.db.rawQuery(
        'SELECT DISTINCT controller_id FROM maintenance WHERE controller_id IS NOT NULL');
    for (final r in ticketRows) {
      protectedIds.add(r['controller_id'] as int);
    }
    final sessionRows =
        await AppDb.db.query('sessions', columns: ['controller_ids'], where: 'controller_ids IS NOT NULL');
    for (final r in sessionRows) {
      for (final id in sessionControllerIds(r)) {
        protectedIds.add(id);
      }
    }
    var protectedMax = 0;
    for (final r in all) {
      final code = int.tryParse('${r['code']}');
      if (code == null) continue;
      final id = r['id'] as int;
      if (r['partition_id'] != null || r['status'] != 'ok' || protectedIds.contains(id)) {
        if (code > protectedMax) protectedMax = code;
      }
    }
    if (n < protectedMax) {
      throw Exception(
          'لا يمكن تقليل العدد إلى $n — الدراع $protectedMax معيّن لوحدة أو له سجل صيانة؛ ألغِ التعيين أو أغلق التذكرة أولًا');
    }
    final doomed = <int>[];
    for (final r in all) {
      final code = int.tryParse('${r['code']}');
      if (code != null && code > n && code <= maxCode) doomed.add(r['id'] as int);
    }
    await AppDb.db.transaction((t) async {
      for (final id in doomed) {
        await t.delete('controllers', where: 'id = ?', whereArgs: [id]);
      }
    });
    await Audit.log('تقليل عدد الدراعات', entity: 'controllers', after: {'count': n, 'removed': doomed.length});
    return (added: 0, removed: doomed.length);
  }

  /// تغيير الوحدة المرتبطة بدراع (التعيين من الإعدادات).
  static Future<void> setAssignment(int controllerId, int? partitionId) async {
    await AppDb.db.update('controllers', {'partition_id': partitionId}, where: 'id = ?', whereArgs: [controllerId]);
    await Audit.log('تعيين يد تحكم', entity: 'controller:$controllerId', after: {'partition': partitionId});
  }

  /// بدائل متاحة للاستبدال: سليمة، غير معيّنة لوحدة عليها جلسة نشطة، وليست من
  /// الوحدة نفسها ولا ضمن المستبعدات.
  static Future<List<Map<String, Object?>>> availableReplacements(
      {required int excludePartitionId, List<int> excludeIds = const []}) async {
    final rows = await AppDb.db.rawQuery('''
      SELECT c.*, p.name AS partition_name FROM controllers c
      LEFT JOIN partitions p ON p.id = c.partition_id
      WHERE c.status = 'ok'
      AND (c.partition_id IS NULL OR c.partition_id NOT IN (
        SELECT partition_id FROM sessions WHERE status IN ('active','paused','ended')))
      ORDER BY CAST(c.code AS INTEGER), c.code''');
    return [
      for (final r in rows)
        if (r['partition_id'] != excludePartitionId && !excludeIds.contains(r['id'] as int)) r,
    ];
  }

  /// استبدال يد تحكم خلال جلسة: تُفتح تذكرة صيانة للقديمة بسبب موثّق (فتُعلَّم
  /// «تحتاج صيانة» ولا تُسلَّم مجددًا حتى تُغلق التذكرة)، وتُسند البديلة للوحدة
  /// وللجلسة. التذكرة تظهر في التقارير ← الصيانة.
  static Future<void> swapController({
    required int oldControllerId,
    required int newControllerId,
    required int partitionId,
    required int sessionId,
    required String reason,
  }) async {
    if (oldControllerId == newControllerId) throw Exception('اختر يد تحكم بديلة مختلفة');
    if (reason.trim().isEmpty) throw Exception('اكتب سبب الاستبدال');
    final fresh = await AppDb.db.query('controllers', where: 'id = ?', whereArgs: [newControllerId], limit: 1);
    if (fresh.isEmpty) throw Exception('يد التحكم البديلة غير موجودة');
    if (fresh.first['status'] != 'ok') throw Exception('يد التحكم البديلة غير متاحة — تحتاج صيانة');
    await AppDb.db.transaction((t) async {
      await t.insert('maintenance', {
        'partition_id': partitionId,
        'controller_id': oldControllerId,
        'kind': 'استبدال يد تحكم',
        'description': reason.trim(),
        'status': 'open',
        'opened_at': _now(),
      });
      await t.update('controllers', {'status': 'faulty'}, where: 'id = ?', whereArgs: [oldControllerId]);
      await t.update('controllers', {'partition_id': partitionId}, where: 'id = ?', whereArgs: [newControllerId]);
      final s = await t.query('sessions', where: 'id = ?', whereArgs: [sessionId], limit: 1);
      if (s.isNotEmpty) {
        final ids = sessionControllerIds(s.first).map((e) => e == oldControllerId ? newControllerId : e).toList();
        if (!ids.contains(newControllerId)) ids.add(newControllerId);
        await t.update('sessions', {'controller_ids': jsonEncode(ids)}, where: 'id = ?', whereArgs: [sessionId]);
      }
    });
    await Audit.log('استبدال يد تحكم', entity: 'controller:$oldControllerId',
        after: {'replacement': newControllerId, 'partition': partitionId, 'reason': reason.trim()});
  }

  static Future<double> costBetween(int fromMs, int toMs) async {
    final r = await AppDb.db.rawQuery(
        "SELECT IFNULL(SUM(cost),0) c FROM maintenance WHERE closed_at BETWEEN ? AND ?", [fromMs, toMs]);
    return (r.first['c'] as num).toDouble();
  }
}
