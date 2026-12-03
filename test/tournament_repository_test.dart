import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/models/tournament.dart';
import 'package:playhub_manager/src/data/repositories/tournament_repository.dart';

import 'helpers/test_fixtures.dart';

void main() {
  late TestFixtures fixture;
  late TournamentRepository tournaments;

  setUp(() async {
    fixture = await TestFixtures.create();
    tournaments = TournamentRepository(fixture.database);
  });

  tearDown(() async {
    await fixture.close();
  });

  test('إنشاء بطولة وإضافة مشاركين وتغيير حالتها', () async {
    final id = await tournaments.create(
      name: 'بطولة الجمعة',
      game: 'FC 25',
      entryFee: 5000,
      maxParticipants: 8,
    );

    final created = await tournaments.findById(id);
    expect(created, isNotNull);
    expect(created!.name, 'بطولة الجمعة');
    expect(created.status, TournamentStatus.upcoming);
    expect(created.entryFee, 5000);

    await tournaments.addParticipant(
      tournamentId: id,
      playerName: 'أحمد',
      paid: true,
    );
    await tournaments.addParticipant(
      tournamentId: id,
      playerName: 'محمد',
    );
    expect(await tournaments.participantCount(id), 2);

    final participants = await tournaments.listParticipants(id);
    expect(participants.length, 2);
    expect(participants.first.paid, isTrue);
    expect(participants.last.paid, isFalse);

    await tournaments.setParticipantPaid(participants.last.id, true);
    final updated = await tournaments.listParticipants(id);
    expect(updated.last.paid, isTrue);

    await tournaments.setStatus(id, TournamentStatus.running);
    final running = await tournaments.findById(id);
    expect(running!.status, TournamentStatus.running);

    await tournaments.removeParticipant(participants.first.id);
    expect(await tournaments.participantCount(id), 1);

    await tournaments.delete(id);
    expect(await tournaments.findById(id), isNull);
  });

  test('قائمة البطولات مرتبة من الأحدث للأقدم', () async {
    await tournaments.create(
      name: 'الأولى',
      game: 'FC 25',
      entryFee: 0,
      maxParticipants: 4,
    );
    await tournaments.create(
      name: 'الثانية',
      game: 'PES',
      entryFee: 0,
      maxParticipants: 4,
    );

    final list = await tournaments.listAll();
    expect(list.length, 2);
    expect(list.first.name, 'الثانية');
    expect(list.last.name, 'الأولى');
  });
}
