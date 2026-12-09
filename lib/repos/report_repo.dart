import '../core/format.dart';
import '../data/database.dart';
import '../data/settings.dart';

class Summary {
  final double revenue, play, items, discounts, refunds, expenses, cash, electronic, balance;
  final int invoices;
  const Summary(this.revenue, this.play, this.items, this.discounts, this.refunds, this.expenses, this.cash,
      this.electronic, this.balance, this.invoices);
  double get net => revenue - expenses;
  double get avgInvoice => invoices == 0 ? 0 : revenue / invoices;
}

class Occupancy {
  final List<double> byHour; // دقائق لعب لكل ساعة من اليوم
  final List<double> byWeekday; // الإثنين=0 ... الأحد=6
  final Map<int, double> byPartition; // دقائق لكل وحدة
  const Occupancy(this.byHour, this.byWeekday, this.byPartition);
}

class ReportRepo {
  static Future<Summary> summary(int from, int to) async {
    final r = (await AppDb.db.rawQuery('''
      SELECT COUNT(*) n, IFNULL(SUM(total - refunded),0) rev, IFNULL(SUM(play_amount),0) play,
             IFNULL(SUM(items_amount),0) items, IFNULL(SUM(discount),0) disc, IFNULL(SUM(refunded),0) ref,
             IFNULL(SUM(cash_amount),0) cash, IFNULL(SUM(electronic_amount),0) el, IFNULL(SUM(balance_amount),0) bal
      FROM invoices WHERE created_at BETWEEN ? AND ?''', [from, to])).first;
    final e = (await AppDb.db.rawQuery(
        "SELECT IFNULL(SUM(amount),0) a FROM cash_movements WHERE kind = 'expense' AND ts BETWEEN ? AND ?", [from, to]))
        .first;
    return Summary(toD(r['rev']), toD(r['play']), toD(r['items']), toD(r['disc']), toD(r['ref']), toD(e['a']),
        toD(r['cash']), toD(r['el']), toD(r['bal']), toI(r['n']));
  }

  static Future<List<Map<String, Object?>>> revenueByDay(int from, int to) => AppDb.db.rawQuery('''
      SELECT strftime('%Y-%m-%d', created_at/1000, 'unixepoch', 'localtime') AS day, COUNT(*) n,
             SUM(total - refunded) AS revenue, SUM(play_amount) AS play, SUM(items_amount) AS items
      FROM invoices WHERE created_at BETWEEN ? AND ? GROUP BY day ORDER BY day''', [from, to]);

  static Future<List<Map<String, Object?>>> revenueByPartition(int from, int to) => AppDb.db.rawQuery('''
      SELECT p.id, p.name, COUNT(DISTINCT s.id) AS sessions, IFNULL(SUM(s.billed_minutes),0) AS minutes,
             IFNULL(SUM(i.total - i.refunded),0) AS revenue
      FROM partitions p
      LEFT JOIN sessions s ON s.partition_id = p.id AND s.status = 'paid' AND s.type != 'direct' AND s.start_ts BETWEEN ? AND ?
      LEFT JOIN invoices i ON i.session_id = s.id
      GROUP BY p.id ORDER BY revenue DESC''', [from, to]);

  static Future<List<Map<String, Object?>>> byStaff(int from, int to) => AppDb.db.rawQuery('''
      SELECT u.username, COUNT(i.id) AS invoices, IFNULL(SUM(i.total - i.refunded),0) AS revenue,
             IFNULL(SUM(i.discount),0) AS discounts, IFNULL(SUM(i.refunded),0) AS refunds
      FROM users u LEFT JOIN invoices i ON i.user_id = u.id AND i.created_at BETWEEN ? AND ?
      GROUP BY u.id ORDER BY revenue DESC''', [from, to]);

  static Future<List<Map<String, Object?>>> byServiceType(int from, int to) => AppDb.db.rawQuery('''
      SELECT s.type, COUNT(*) n, SUM(i.play_amount) AS play
      FROM invoices i JOIN sessions s ON s.id = i.session_id
      WHERE i.created_at BETWEEN ? AND ? AND s.type != 'direct' GROUP BY s.type''', [from, to]);

  static Future<List<Map<String, Object?>>> expenses(int from, int to) => AppDb.db.rawQuery('''
      SELECT m.*, u.username FROM cash_movements m LEFT JOIN users u ON u.id = m.user_id
      WHERE m.kind = 'expense' AND m.ts BETWEEN ? AND ? ORDER BY m.ts DESC''', [from, to]);

  static Future<List<Map<String, Object?>>> discountsReport(int from, int to) => AppDb.db.rawQuery('''
      SELECT i.id, i.created_at, i.discount, i.discount_reason, u.username FROM invoices i
      LEFT JOIN users u ON u.id = i.user_id WHERE i.discount > 0 AND i.created_at BETWEEN ? AND ?
      ORDER BY i.created_at DESC''', [from, to]);

  static Future<List<Map<String, Object?>>> topCustomers(int from, int to) => AppDb.db.rawQuery('''
      SELECT c.name, c.phone, COUNT(i.id) AS invoices, SUM(i.total) AS spent, c.loyalty_points
      FROM invoices i JOIN customers c ON c.id = i.customer_id WHERE i.created_at BETWEEN ? AND ?
      GROUP BY c.id ORDER BY spent DESC LIMIT 50''', [from, to]);

  /// الإشغال: يُوزَّع زمن اللعب الفعلي على ساعات اليوم وأيام الأسبوع والوحدات.
  static Future<Occupancy> occupancy(int from, int to) async {
    final rows = await AppDb.db.rawQuery('''
      SELECT partition_id, start_ts, end_ts, paused_total_ms FROM sessions
      WHERE end_ts IS NOT NULL AND type != 'direct' AND start_ts BETWEEN ? AND ?''', [from, to]);
    final hours = List<double>.filled(24, 0);
    final days = List<double>.filled(7, 0);
    final parts = <int, double>{};
    for (final r in rows) {
      final s = toI(r['start_ts']);
      final e = toI(r['end_ts']);
      final paused = toI(r['paused_total_ms']);
      final totalMs = e - s - paused;
      if (totalMs <= 0) continue;
      parts[toI(r['partition_id'])] = (parts[toI(r['partition_id'])] ?? 0) + totalMs / 60000;
      // توزيع على الساعات (بخطوة دقيقة تقريبًا عبر قفزات 5 دقائق لخفة الحساب)
      final ratio = totalMs / (e - s);
      var cur = s;
      while (cur < e) {
        final next = (cur + 5 * 60000) < e ? cur + 5 * 60000 : e;
        final d = dt(cur);
        final mins = (next - cur) / 60000 * ratio;
        hours[d.hour] += mins;
        days[d.weekday - 1] += mins;
        cur = next;
      }
    }
    return Occupancy(hours, days, parts);
  }

  static Future<int> countDays(int from, int to) async => ((to - from) / 86400000).ceil().clamp(1, 3650);

  static double openMinutesPerDay() => Settings.getD('open_hours_per_day') * 60;

  // ===== مخزون / عملاء / صيانة / بطولات للتقارير =====
  static Future<List<Map<String, Object?>>> tournamentsReport() => AppDb.db.rawQuery('''
      SELECT t.name, t.mode, t.status, t.winner, t.fee,
             (SELECT COUNT(*) FROM tournament_players p WHERE p.tournament_id = t.id) AS players,
             (SELECT COUNT(*) FROM tournament_players p WHERE p.tournament_id = t.id AND p.paid = 1) * t.fee AS fees
      FROM tournaments t ORDER BY t.created_at DESC''');
}
