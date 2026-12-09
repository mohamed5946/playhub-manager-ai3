import 'dart:math';
import '../core/format.dart';
import '../data/database.dart';

class TournamentRepo {
  static int _now() => DateTime.now().millisecondsSinceEpoch;

  static Future<List<Map<String, Object?>>> all() => AppDb.db.rawQuery('''
      SELECT t.*, (SELECT COUNT(*) FROM tournament_players p WHERE p.tournament_id = t.id) AS players
      FROM tournaments t ORDER BY t.created_at DESC''');

  static Future<int> create({required String name, String? game, required String mode, double fee = 0, String? prize}) =>
      AppDb.db.insert('tournaments', {
        'name': name, 'game': game, 'mode': mode, 'fee': fee, 'prize': prize, 'status': 'registration', 'created_at': _now(),
      });

  static Future<List<Map<String, Object?>>> players(int tid) =>
      AppDb.db.query('tournament_players', where: 'tournament_id = ?', whereArgs: [tid], orderBy: 'id');

  static Future<void> addPlayer(int tid, String name, {int? customerId, bool paid = false}) async {
    final t = (await AppDb.db.query('tournaments', where: 'id = ?', whereArgs: [tid])).first;
    if (t['status'] != 'registration') throw Exception('التسجيل مغلق — البطولة بدأت');
    await AppDb.db.insert('tournament_players',
        {'tournament_id': tid, 'customer_id': customerId, 'name': name, 'paid': paid ? 1 : 0});
  }

  static Future<void> setPaid(int playerId, bool paid) =>
      AppDb.db.update('tournament_players', {'paid': paid ? 1 : 0}, where: 'id = ?', whereArgs: [playerId]);

  static Future<void> removePlayer(int playerId) =>
      AppDb.db.delete('tournament_players', where: 'id = ?', whereArgs: [playerId]);

  static Future<List<Map<String, Object?>>> matches(int tid) => AppDb.db.rawQuery('''
      SELECT m.*, a.name AS n1, b.name AS n2, w.name AS wname
      FROM tournament_matches m
      LEFT JOIN tournament_players a ON a.id = m.p1
      LEFT JOIN tournament_players b ON b.id = m.p2
      LEFT JOIN tournament_players w ON w.id = m.winner
      WHERE m.tournament_id = ? ORDER BY m.round, m.slot''', [tid]);

  /// بدء البطولة وتوليد الجدول: خروج المغلوب / دوري / تحدٍّ ودي.
  static Future<void> start(int tid) async {
    final t = (await AppDb.db.query('tournaments', where: 'id = ?', whereArgs: [tid])).first;
    final ps = await players(tid);
    final ids = [for (final p in ps) p['id'] as int];
    final mode = t['mode'] as String;
    if (ids.length < 2) throw Exception('يلزم لاعبان على الأقل');
    ids.shuffle(Random());
    await AppDb.db.transaction((tx) async {
      if (mode == 'league') {
        var slot = 0;
        for (var i = 0; i < ids.length; i++) {
          for (var j = i + 1; j < ids.length; j++) {
            await tx.insert('tournament_matches',
                {'tournament_id': tid, 'round': 1, 'slot': slot++, 'p1': ids[i], 'p2': ids[j]});
          }
        }
      } else if (mode == 'friendly') {
        await tx.insert('tournament_matches',
            {'tournament_id': tid, 'round': 1, 'slot': 0, 'p1': ids[0], 'p2': ids[1]});
      } else {
        // knockout: حجم الشجرة أسّ للعدد 2، واللاعبون الزائدون يمرون تلقائيًا (Bye)
        var size = 2;
        while (size < ids.length) {
          size *= 2;
        }
        final slots = <int?>[...ids, ...List<int?>.filled(size - ids.length, null)];
        for (var i = 0; i < size ~/ 2; i++) {
          final a = slots[i];
          final b = slots[size - 1 - i];
          final bye = (a == null) != (b == null);
          await tx.insert('tournament_matches', {
            'tournament_id': tid, 'round': 1, 'slot': i,
            'p1': a ?? b, 'p2': bye ? null : b,
            'winner': bye ? (a ?? b) : null,
          });
        }
      }
      await tx.update('tournaments', {'status': 'running'}, where: 'id = ?', whereArgs: [tid]);
    });
    if (mode == 'knockout') await _advanceKnockout(tid);
  }

  static Future<void> recordResult(int matchId, int s1, int s2) async {
    final m = (await AppDb.db.query('tournament_matches', where: 'id = ?', whereArgs: [matchId])).first;
    if (s1 == s2) throw Exception('لا يوجد تعادل في هذه المباراة — حدد فائزًا');
    final winner = s1 > s2 ? m['p1'] : m['p2'];
    await AppDb.db.update('tournament_matches', {'score1': s1, 'score2': s2, 'winner': winner},
        where: 'id = ?', whereArgs: [matchId]);
    final tid = toI(m['tournament_id']);
    final t = (await AppDb.db.query('tournaments', where: 'id = ?', whereArgs: [tid])).first;
    if (t['mode'] == 'knockout') {
      await _advanceKnockout(tid);
    } else if (t['mode'] == 'friendly') {
      await _finish(tid, winner as int?);
    }
  }

  /// ينشئ مباريات الدور التالي كلما اكتمل دور، وينهي البطولة عند وجود فائز نهائي.
  static Future<void> _advanceKnockout(int tid) async {
    while (true) {
      final ms = await AppDb.db.query('tournament_matches',
          where: 'tournament_id = ?', whereArgs: [tid], orderBy: 'round, slot');
      if (ms.isEmpty) return;
      final lastRound = ms.map((e) => toI(e['round'])).reduce(max);
      final cur = ms.where((e) => toI(e['round']) == lastRound).toList();
      if (cur.any((e) => e['winner'] == null)) return;
      if (cur.length == 1) {
        await _finish(tid, cur.first['winner'] as int?);
        return;
      }
      final winners = [for (final m in cur) m['winner'] as int];
      for (var i = 0; i < winners.length; i += 2) {
        await AppDb.db.insert('tournament_matches', {
          'tournament_id': tid, 'round': lastRound + 1, 'slot': i ~/ 2, 'p1': winners[i], 'p2': winners[i + 1],
        });
      }
    }
  }

  static Future<void> _finish(int tid, int? winnerId) async {
    String? name;
    if (winnerId != null) {
      final p = await AppDb.db.query('tournament_players', where: 'id = ?', whereArgs: [winnerId]);
      name = p.isEmpty ? null : p.first['name'] as String;
    }
    await AppDb.db.update('tournaments', {'status': 'finished', 'winner': name}, where: 'id = ?', whereArgs: [tid]);
  }

  /// ترتيب الدوري: 3 نقاط للفوز.
  static Future<void> finishLeagueIfDone(int tid) async {
    final ms = await AppDb.db.query('tournament_matches', where: 'tournament_id = ?', whereArgs: [tid]);
    if (ms.isEmpty || ms.any((m) => m['winner'] == null)) return;
    final st = await standings(tid);
    await _finish(tid, st.isEmpty ? null : st.first['id'] as int);
  }

  static Future<List<Map<String, Object?>>> standings(int tid) async {
    final ps = await players(tid);
    final ms = await AppDb.db.query('tournament_matches', where: "tournament_id = ? AND winner IS NOT NULL", whereArgs: [tid]);
    final rows = <Map<String, Object?>>[];
    for (final p in ps) {
      final id = p['id'] as int;
      var w = 0, played = 0, gf = 0, ga = 0;
      for (final m in ms) {
        if (m['p1'] == id || m['p2'] == id) {
          played++;
          if (m['winner'] == id) w++;
          final mine = m['p1'] == id ? toI(m['score1']) : toI(m['score2']);
          final theirs = m['p1'] == id ? toI(m['score2']) : toI(m['score1']);
          gf += mine;
          ga += theirs;
        }
      }
      rows.add({'id': id, 'name': p['name'], 'played': played, 'wins': w, 'points': w * 3, 'diff': gf - ga});
    }
    rows.sort((a, b) {
      final c = toI(b['points']).compareTo(toI(a['points']));
      return c != 0 ? c : toI(b['diff']).compareTo(toI(a['diff']));
    });
    return rows;
  }

  /// إيرادات رسوم الاشتراك المدفوعة للبطولة.
  static Future<double> feesCollected(int tid) async {
    final r = await AppDb.db.rawQuery('''
      SELECT IFNULL(SUM(t.fee),0) f FROM tournament_players p JOIN tournaments t ON t.id = p.tournament_id
      WHERE p.tournament_id = ? AND p.paid = 1''', [tid]);
    return toD(r.first['f']);
  }
}
