/// حالة البطولة.
enum TournamentStatus {
  upcoming('upcoming', 'قادمة'),
  running('running', 'جارية'),
  finished('finished', 'منتهية'),
  cancelled('cancelled', 'ملغاة');

  const TournamentStatus(this.name, this.label);

  final String name;
  final String label;

  static TournamentStatus fromName(String name) =>
      TournamentStatus.values.firstWhere(
        (status) => status.name == name,
        orElse: () => TournamentStatus.upcoming,
      );
}

/// بطولة ألعاب في المحل — رسوم اشتراك وعدد مشاركين وحالة.
class Tournament {
  const Tournament({
    required this.id,
    required this.name,
    required this.game,
    required this.entryFee,
    required this.maxParticipants,
    required this.status,
    required this.createdAt,
    this.startAt,
  });

  final int id;
  final String name;
  final String game;

  /// رسوم الاشتراك بالأقروش.
  final int entryFee;
  final int maxParticipants;
  final TournamentStatus status;
  final DateTime? startAt;
  final DateTime createdAt;

  factory Tournament.fromMap(Map<String, Object?> map) => Tournament(
        id: map['id'] as int,
        name: map['name'] as String,
        game: map['game'] as String,
        entryFee: map['entry_fee'] as int,
        maxParticipants: map['max_participants'] as int,
        status: TournamentStatus.fromName(map['status'] as String? ?? 'upcoming'),
        startAt: map['start_at'] == null
            ? null
            : DateTime.parse(map['start_at'] as String),
        createdAt: DateTime.parse(map['created_at'] as String),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'name': name,
        'game': game,
        'entry_fee': entryFee,
        'max_participants': maxParticipants,
        'status': status.name,
        'start_at': startAt?.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
      };
}

/// مشارك في بطولة.
class TournamentParticipant {
  const TournamentParticipant({
    required this.id,
    required this.tournamentId,
    required this.playerName,
    required this.paid,
    required this.createdAt,
  });

  final int id;
  final int tournamentId;
  final String playerName;

  /// دفع رسوم الاشتراك.
  final bool paid;
  final DateTime createdAt;

  factory TournamentParticipant.fromMap(Map<String, Object?> map) =>
      TournamentParticipant(
        id: map['id'] as int,
        tournamentId: map['tournament_id'] as int,
        playerName: map['player_name'] as String,
        paid: (map['paid'] as int? ?? 0) == 1,
        createdAt: DateTime.parse(map['created_at'] as String),
      );
}
