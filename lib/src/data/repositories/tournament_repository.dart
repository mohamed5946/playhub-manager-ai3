import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/tournament.dart';

/// البطولات والمشاركون — تُخزَّن محليًا وتُدار من شاشة البطولات.
class TournamentRepository {
  TournamentRepository(this._appDatabase);

  final AppDatabase _appDatabase;

  Database get _db => _appDatabase.database;

  Future<List<Tournament>> listAll() async {
    final rows = await _db.query('tournaments', orderBy: 'id DESC');
    return rows.map(Tournament.fromMap).toList();
  }

  Future<Tournament?> findById(int id) async {
    final rows = await _db.query(
      'tournaments',
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Tournament.fromMap(rows.first);
  }

  Future<int> create({
    required String name,
    required String game,
    required int entryFee,
    required int maxParticipants,
    DateTime? startAt,
  }) async {
    final now = DateTime.now().toIso8601String();
    return _db.insert('tournaments', <String, Object?>{
      'name': name.trim(),
      'game': game.trim(),
      'entry_fee': entryFee,
      'max_participants': maxParticipants,
      'start_at': startAt?.toIso8601String(),
      'status': TournamentStatus.upcoming.name,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> setStatus(int id, TournamentStatus status) async {
    await _db.update(
      'tournaments',
      <String, Object?>{
        'status': status.name,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> delete(int id) async {
    await _db.delete(
      'tournaments',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<List<TournamentParticipant>> listParticipants(
    int tournamentId,
  ) async {
    final rows = await _db.query(
      'tournament_participants',
      where: 'tournament_id = ?',
      whereArgs: <Object?>[tournamentId],
      orderBy: 'id ASC',
    );
    return rows.map(TournamentParticipant.fromMap).toList();
  }

  Future<int> participantCount(int tournamentId) async {
    final rows = await _db.rawQuery(
      'SELECT COUNT(*) AS c FROM tournament_participants WHERE tournament_id = ?',
      <Object?>[tournamentId],
    );
    return (rows.first['c'] as num?)?.toInt() ?? 0;
  }

  Future<int> addParticipant({
    required int tournamentId,
    required String playerName,
    bool paid = false,
  }) async {
    return _db.insert('tournament_participants', <String, Object?>{
      'tournament_id': tournamentId,
      'player_name': playerName.trim(),
      'paid': paid ? 1 : 0,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> setParticipantPaid(int id, bool paid) async {
    await _db.update(
      'tournament_participants',
      <String, Object?>{'paid': paid ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> removeParticipant(int id) async {
    await _db.delete(
      'tournament_participants',
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }
}
