import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../core/format.dart';
import '../data/audit.dart';
import '../data/database.dart';

class ShiftSummary {
  final double opening, cashIn, deposits, expenses, refunds, withdrawals, expected;
  const ShiftSummary(this.opening, this.cashIn, this.deposits, this.expenses, this.refunds, this.withdrawals, this.expected);
}

class ShiftRepo {
  static int _now() => DateTime.now().millisecondsSinceEpoch;

  static Future<Map<String, Object?>?> openShiftFor(int userId) async {
    final r = await AppDb.db.query('shifts',
        where: "user_id = ? AND status = 'open'", whereArgs: [userId], limit: 1);
    return r.isEmpty ? null : r.first;
  }

  static Future<List<Map<String, Object?>>> openShifts() => AppDb.db.rawQuery(
      "SELECT s.*, u.username FROM shifts s JOIN users u ON u.id = s.user_id WHERE s.status = 'open'");

  static Future<int> open(int userId, double openingBalance) async {
    if (await openShiftFor(userId) != null) throw Exception('لديك وردية مفتوحة بالفعل');
    // v1.3.6 — الخزنة ثابتة (درج المكتب): الرصيد الافتتاحي المتوقع =
    // رصيد الخزنة المرحَّل من الوردية السابقة؛ أي عدّ أقل منه تحذير عجز
    // يبقى ظاهرًا حتى يُقرّه المالك، ثم يختفي نهائيًا.
    final expected = await safeBalance();
    final id = await AppDb.db.insert('shifts', {
      'user_id': userId,
      'open_ts': _now(),
      'opening_balance': openingBalance,
      'status': 'open',
    });
    // حركات الخزنة المعلّقة تُطوى في افتتاح هذه الوردية (فلا تُحسب مرتين).
    await AppDb.db.rawUpdate(
        'UPDATE safe_movements SET applied_shift_id = ? WHERE applied_shift_id IS NULL', [id]);
    if (openingBalance < expected - 0.009) {
      await AppDb.db.insert('safe_alerts', {
        'shift_id': id,
        'expected': expected,
        'counted': openingBalance,
        'shortfall': expected - openingBalance,
        'created_ts': _now(),
      });
      await Audit.log('تحذير عجز افتتاح وردية',
          entity: 'shift:$id', after: {'expected': expected, 'counted': openingBalance});
    }
    await Audit.log('فتح وردية', entity: 'shift:$id', after: {'opening': openingBalance});
    return id;
  }

  // ===== الخزنة الثابتة عبر الورديات (v1.3.6) =====
  /// رصيد الخزنة الثابتة (درج المكتب) (v1.3.6): فعليّ آخر وردية مغلقة +
  /// حركات الخزنة خارج الورديات التي لم تُطوَ بعد في افتتاح وردية؛
  /// وإن كانت هناك وردية مفتوحة فالدرج «فيها»: متوقَّعها + تلك الحركات.
  /// الربط برقم الوردية لا بالوقت — حركتان في نفس الميلي ثانية لا
  /// تُحسبان مرتين ولا تضيعان (الخلل الذي كشفته اختبارات v1.3.6).
  static Future<double> safeBalance() async {
    double kinds(List<Map<String, Object?>> rows) {
      double g(String k) {
        for (final r in rows) {
          if (r['kind'] == k) return toD(r['a']);
        }
        return 0;
      }

      return g('receipt') + g('deposit') - g('expense') - g('refund') - g('withdraw');
    }

    final unsettled = await AppDb.db.rawQuery(
        'SELECT kind, SUM(amount) a FROM safe_movements WHERE applied_shift_id IS NULL GROUP BY kind');
    final open = await AppDb.db.rawQuery(
        "SELECT id FROM shifts WHERE status='open' ORDER BY open_ts DESC, id DESC LIMIT 1");
    if (open.isNotEmpty) {
      final sm = await summary(open.first['id'] as int);
      return sm.expected + kinds(unsettled);
    }
    final last = await AppDb.db.rawQuery(
        "SELECT actual, expected FROM shifts WHERE status='closed' ORDER BY close_ts DESC, id DESC LIMIT 1");
    var base = 0.0;
    if (last.isNotEmpty) {
      final r = last.first;
      base = r['actual'] != null ? toD(r['actual']) : toD(r['expected']);
    }
    return base + kinds(unsettled);
  }

  static Future<List<Map<String, Object?>>> safeMovements({int limit = 60}) => AppDb.db.rawQuery(
      'SELECT m.*, u.username FROM safe_movements m LEFT JOIN users u ON u.id = m.user_id ORDER BY m.ts DESC LIMIT ?',
      [limit]);

  /// حركة خزنة بلا وردية مفتوحة — تُسجَّل على الخزنة الثابتة مباشرة،
  /// لا على أي وردية مغلقة (فلا يتغيّر سجلّها بعد إغلاقها).
  static Future<void> recordSafeMovement(String kind, double amount, int userId,
      {String? note, int? invoiceId, DatabaseExecutor? ex}) async {
    if (amount <= 0) throw Exception('المبلغ يجب أن يكون أكبر من صفر');
    final e = ex ?? AppDb.db;
    await e.insert('safe_movements', {
      'kind': kind,
      'amount': amount,
      'note': note,
      'invoice_id': invoiceId,
      'user_id': userId,
      'ts': _now(),
    });
    if (kind != 'receipt') {
      await Audit.log('حركة خزنة (بلا وردية): $kind', entity: 'safe', after: {'amount': amount, 'note': note});
    }
  }

  /// تسجيل حركة خزنة: على وردية المستخدم المفتوحة إن وُجدت، وإلا على
  /// الخزنة الثابتة مباشرة — فالمصروف لا يضيع أبدًا لعدم وجود وردية
  /// مفتوحة. تعيد (على وردية؟، رقم الوردية أو null).
  static Future<({bool inShift, int? shiftId})> recordMovement({
    required String kind,
    required double amount,
    required int userId,
    String? note,
    int? invoiceId,
  }) async {
    final shift = await openShiftFor(userId);
    if (shift != null) {
      await addMovement(shift['id'] as int, kind, amount, userId, note: note, invoiceId: invoiceId);
      return (inShift: true, shiftId: shift['id'] as int);
    }
    await recordSafeMovement(kind, amount, userId, note: note, invoiceId: invoiceId);
    return (inShift: false, shiftId: null);
  }

  /// تحذيرات عجز الافتتاح غير المُقَرّة.
  static Future<List<Map<String, Object?>>> pendingSafeAlerts() =>
      AppDb.db.query('safe_alerts', where: 'acknowledged = 0', orderBy: 'created_ts DESC');

  /// إقرار المالك لتحذير عجز الافتتاح — يختفي نهائيًا بعدها.
  static Future<void> acknowledgeSafeAlert(int alertId, int userId) async {
    await AppDb.db.update('safe_alerts',
        {'acknowledged': 1, 'acknowledged_at': _now(), 'acknowledged_by': userId},
        where: 'id = ? AND acknowledged = 0', whereArgs: [alertId]);
    await Audit.log('إقرار تحذير عجز افتتاح', entity: 'safe_alert:$alertId', after: {'by': userId});
  }

  static Future<void> addMovement(int shiftId, String kind, double amount, int userId,
      {String? note, int? invoiceId, DatabaseExecutor? ex}) async {
    if (amount <= 0) throw Exception('المبلغ يجب أن يكون أكبر من صفر');
    final e = ex ?? AppDb.db;
    await e.insert('cash_movements', {
      'shift_id': shiftId,
      'kind': kind,
      'amount': amount,
      'note': note,
      'invoice_id': invoiceId,
      'user_id': userId,
      'ts': _now(),
    });
    if (kind != 'receipt') {
      await Audit.log('حركة خزنة: $kind', entity: 'shift:$shiftId', after: {'amount': amount, 'note': note});
    }
  }

  static Future<ShiftSummary> summary(int shiftId) async {
    final s = await AppDb.db.query('shifts', where: 'id = ?', whereArgs: [shiftId], limit: 1);
    final opening = (s.first['opening_balance'] as num).toDouble();
    final rows = await AppDb.db.rawQuery(
        'SELECT kind, SUM(amount) a FROM cash_movements WHERE shift_id = ? GROUP BY kind', [shiftId]);
    double g(String k) {
      for (final r in rows) {
        if (r['kind'] == k) return (r['a'] as num).toDouble();
      }
      return 0;
    }

    final cashIn = g('receipt'), dep = g('deposit'), exp = g('expense'), ref = g('refund'), wd = g('withdraw');
    return ShiftSummary(opening, cashIn, dep, exp, ref, wd, opening + cashIn + dep - exp - ref - wd);
  }

  static Future<List<Map<String, Object?>>> movements(int shiftId) =>
      AppDb.db.query('cash_movements', where: 'shift_id = ?', whereArgs: [shiftId], orderBy: 'ts DESC');

  /// إغلاق: رصيد متوقع مقابل فعلي وفرق موثّق.
  static Future<double> close(int shiftId, double actual, {String? note}) async {
    final sm = await summary(shiftId);
    final diff = actual - sm.expected;
    await AppDb.db.update(
      'shifts',
      {'close_ts': _now(), 'expected': sm.expected, 'actual': actual, 'difference': diff, 'status': 'closed', 'note': note},
      where: 'id = ?',
      whereArgs: [shiftId],
    );
    await Audit.log('إغلاق وردية', entity: 'shift:$shiftId', after: {'expected': sm.expected, 'actual': actual, 'diff': diff});
    return diff;
  }

  static Future<List<Map<String, Object?>>> history({int limit = 60}) => AppDb.db.rawQuery(
      'SELECT s.*, u.username FROM shifts s JOIN users u ON u.id = s.user_id ORDER BY s.open_ts DESC LIMIT ?', [limit]);

  static Future<int> unreviewedDiffCount() async {
    final r = await AppDb.db.rawQuery(
        "SELECT COUNT(*) c FROM shifts WHERE status='closed' AND ABS(IFNULL(difference,0)) > 0.009 AND close_ts > ?",
        [DateTime.now().subtract(const Duration(days: 1)).millisecondsSinceEpoch]);
    return r.first['c'] as int;
  }
}
