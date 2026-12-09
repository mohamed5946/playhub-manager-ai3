import 'package:sqflite_common_ffi/sqflite_ffi.dart';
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
    final id = await AppDb.db.insert('shifts', {
      'user_id': userId,
      'open_ts': _now(),
      'opening_balance': openingBalance,
      'status': 'open',
    });
    await Audit.log('فتح وردية', entity: 'shift:$id', after: {'opening': openingBalance});
    return id;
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
