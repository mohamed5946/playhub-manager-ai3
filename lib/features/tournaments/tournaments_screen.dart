import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/customer_repo.dart';
import '../../repos/tournament_repo.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX;

String modeLabel(String m) => switch (m) { 'knockout' => 'خروج المغلوب', 'league' => 'دوري', _ => 'تحدٍّ ودي' };
String statusLabel(String s) => switch (s) { 'registration' => 'التسجيل مفتوح', 'running' => 'جارية', _ => 'منتهية' };
Color statusColor(String s) => switch (s) { 'registration' => C.amber, 'running' => C.cyan, _ => C.green };

class TournamentsScreen extends ConsumerWidget {
  const TournamentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(revisionProvider);
    final user = ref.watch(currentUserProvider)!;
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('البطولات والتحديات', subtitle: 'خروج المغلوب، دوري، وتحديات ودية', actions: [
          if (Perm.manageTournaments(user.role)) PHButton('بطولة جديدة', icon: Icons.add_rounded, onTap: () => _create(context, ref)),
        ]),
        Expanded(
          child: FutureBuilder<List<Map<String, Object?>>>(
            future: TournamentRepo.all(),
            builder: (c, s) {
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              if (s.data!.isEmpty) return const EmptyState(icon: Icons.emoji_events_rounded, title: 'لا توجد بطولات', hint: 'أنشئ أول بطولة وسجّل اللاعبين');
              return SingleChildScrollView(
                child: Wrap(spacing: 18, runSpacing: 18, children: [
                  for (int i = 0; i < s.data!.length; i++)
                    Staggered(
                      index: i,
                      child: SizedBox(
                        width: 330,
                        child: Pressable(
                          onTap: () => _open(context, ref, s.data![i]),
                          builder: (_, __) => Glass(
                            glow: statusColor('${s.data![i]['status']}'),
                            padding: const EdgeInsets.all(22),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                const Icon(Icons.emoji_events_rounded, color: C.amber),
                                const SizedBox(width: 10),
                                Expanded(child: Text('${s.data![i]['name']}', style: T.h3, maxLines: 1, overflow: TextOverflow.ellipsis)),
                              ]),
                              const SizedBox(height: 10),
                              Text('${s.data![i]['game'] ?? ''} · ${modeLabel('${s.data![i]['mode']}')}', style: T.small),
                              const SizedBox(height: 14),
                              Row(children: [
                                StatusPill(statusLabel('${s.data![i]['status']}'), statusColor('${s.data![i]['status']}')),
                                const Spacer(),
                                Text('${s.data![i]['players']} لاعب', style: T.small),
                              ]),
                              if (s.data![i]['winner'] != null) ...[
                                const SizedBox(height: 12),
                                Text('🏆 ${s.data![i]['winner']}', style: T.body.copyWith(color: C.amber, fontWeight: FontWeight.w800)),
                              ],
                            ]),
                          ),
                        ),
                      ),
                    ),
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final game = TextEditingController();
    final fee = TextEditingController(text: '0');
    final prize = TextEditingController();
    var mode = 'knockout';
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: 'بطولة جديدة',
        width: 500,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHField(controller: name, label: 'اسم البطولة', autofocus: true),
          const SizedBox(height: 12),
          PHField(controller: game, label: 'اللعبة (FIFA / PES ...)'),
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: [for (final m in ['knockout', 'league', 'friendly']) ChoiceChipX(modeLabel(m), selected: mode == m, onTap: () => set(() => mode = m))]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: PHField(controller: fee, label: 'رسوم الاشتراك (ج.م)', number: true)),
            const SizedBox(width: 12),
            Expanded(child: PHField(controller: prize, label: 'الجوائز')),
          ]),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('إنشاء', icon: Icons.check_rounded, onTap: () async {
            if (name.text.trim().isEmpty) return set(() => err = 'اكتب اسم البطولة');
            await TournamentRepo.create(name: name.text.trim(), game: game.text.trim(), mode: mode, fee: double.tryParse(fee.text) ?? 0, prize: prize.text.trim());
            bump(ref);
            if (d.mounted) Navigator.pop(d);
          }),
        ],
      )),
    );
    for (final x in [name, game, fee, prize]) {
      x.dispose();
    }
  }

  Future<void> _open(BuildContext context, WidgetRef ref, Map<String, Object?> t) async {
    await showGlassDialog<void>(context, builder: (_) => _TournamentDialog(tournamentId: t['id'] as int));
    bump(ref);
  }
}

class _TournamentDialog extends ConsumerStatefulWidget {
  final int tournamentId;
  const _TournamentDialog({required this.tournamentId});
  @override
  ConsumerState<_TournamentDialog> createState() => _TournamentDialogState();
}

class _TournamentDialogState extends ConsumerState<_TournamentDialog> {
  Map<String, Object?>? _t;
  List<Map<String, Object?>> _players = [], _matches = [], _standings = [];
  double _fees = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await TournamentRepo.all();
    final t = all.firstWhere((e) => e['id'] == widget.tournamentId);
    final p = await TournamentRepo.players(widget.tournamentId);
    final m = await TournamentRepo.matches(widget.tournamentId);
    final st = await TournamentRepo.standings(widget.tournamentId);
    final f = await TournamentRepo.feesCollected(widget.tournamentId);
    if (!mounted) return;
    setState(() {
      _t = t;
      _players = p;
      _matches = m;
      _standings = st;
      _fees = f;
    });
  }

  void _err(Object e) => toast(context, e.toString().replaceFirst('Exception: ', ''), error: true);

  @override
  Widget build(BuildContext context) {
    final t = _t;
    if (t == null) return const DialogShell(title: 'البطولة', child: SizedBox(height: 100, child: Center(child: CircularProgressIndicator())));
    final reg = t['status'] == 'registration';
    final canManage = Perm.manageTournaments(ref.watch(currentUserProvider)!.role);
    final rounds = <int, List<Map<String, Object?>>>{};
    for (final m in _matches) {
      rounds.putIfAbsent(toI(m['round']), () => []).add(m);
    }
    return DialogShell(
      title: '${t['name']}',
      subtitle: '${modeLabel('${t['mode']}')} · ${t['game'] ?? ''} · رسوم ${egp(toD(t['fee']))} · محصّل ${egp(_fees)}',
      width: 860,
      child: SizedBox(
        height: 460,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (t['winner'] != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(color: C.amber.withOpacity(.12), borderRadius: BorderRadius.circular(18), border: Border.all(color: C.amber.withOpacity(.4))),
                child: Row(children: [
                  const Icon(Icons.emoji_events_rounded, color: C.amber, size: 34),
                  const SizedBox(width: 14),
                  Text('الفائز: ${t['winner']}', style: T.h2.copyWith(color: C.amber)),
                  if (t['prize'] != null) ...[const Spacer(), Text('${t['prize']}', style: T.body)],
                ]),
              ),
            Row(children: [
              Expanded(child: Text('اللاعبون (${_players.length})', style: T.h3)),
              if (reg && canManage) PHButton('إضافة لاعب', icon: Icons.person_add_rounded, kind: BtnKind.soft, onTap: _addPlayer),
              const SizedBox(width: 8),
              if (reg && canManage) PHButton('بدء البطولة', icon: Icons.play_arrow_rounded, kind: BtnKind.success, onTap: _players.length < 2 ? null : () async {
                try {
                  await TournamentRepo.start(widget.tournamentId);
                  await _load();
                } catch (e) {
                  _err(e);
                }
              }),
            ]),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in _players)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(.06), borderRadius: BorderRadius.circular(14), border: Border.all(color: C.line)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('${p['name']}', style: T.body),
                    const SizedBox(width: 8),
                    if (toD(t['fee']) > 0)
                      Pressable(
                        onTap: canManage ? () async {
                          await TournamentRepo.setPaid(p['id'] as int, toI(p['paid']) != 1);
                          _load();
                        } : null,
                        builder: (_, __) => StatusPill(toI(p['paid']) == 1 ? 'دفع' : 'لم يدفع', toI(p['paid']) == 1 ? C.green : C.amber),
                      ),
                    if (reg && canManage) ...[
                      const SizedBox(width: 6),
                      InkWell(onTap: () async {
                        await TournamentRepo.removePlayer(p['id'] as int);
                        _load();
                      }, child: const Icon(Icons.close_rounded, size: 16, color: C.red)),
                    ],
                  ]),
                ),
            ]),
            if (_matches.isNotEmpty) ...[
              const SizedBox(height: 22),
              for (final e in rounds.entries) ...[
                Text(t['mode'] == 'knockout' ? 'الدور ${e.key}' : 'المباريات', style: T.h3.copyWith(color: C.cyan)),
                const SizedBox(height: 8),
                for (final m in e.value) _matchRow(m, canManage),
                const SizedBox(height: 12),
              ],
            ],
            if (t['mode'] == 'league' && _matches.isNotEmpty) ...[
              Text('الترتيب', style: T.h3.copyWith(color: C.amber)),
              const SizedBox(height: 8),
              PHTable(
                flex: const [.6, 2, 1, 1, 1, 1],
                headers: const ['#', 'اللاعب', 'لعب', 'فوز', 'فارق', 'نقاط'],
                rows: [
                  for (int i = 0; i < _standings.length; i++)
                    [
                      Text('${i + 1}', style: T.num(14)),
                      Text('${_standings[i]['name']}', style: T.body),
                      Text('${_standings[i]['played']}', style: T.num(14, w: FontWeight.w600)),
                      Text('${_standings[i]['wins']}', style: T.num(14, w: FontWeight.w600)),
                      Text('${_standings[i]['diff']}', style: T.num(14, w: FontWeight.w600)),
                      Text('${_standings[i]['points']}', style: T.num(15, color: C.cyan)),
                    ],
                ],
              ),
            ],
          ]),
        ),
      ),
      actions: [PHButton('إغلاق', onTap: () => Navigator.pop(context))],
    );
  }

  Widget _matchRow(Map<String, Object?> m, bool canManage) {
    final done = m['winner'] != null;
    final bye = m['p2'] == null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: Colors.white.withOpacity(.04), borderRadius: BorderRadius.circular(16), border: Border.all(color: done ? C.green.withOpacity(.3) : C.line)),
      child: Row(children: [
        Expanded(child: Text('${m['n1'] ?? '—'}', style: T.body.copyWith(fontWeight: m['winner'] == m['p1'] && done ? FontWeight.w900 : FontWeight.w600, color: m['winner'] == m['p1'] && done ? C.green : C.text), textAlign: TextAlign.center)),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(color: Colors.white.withOpacity(.07), borderRadius: BorderRadius.circular(10)),
          child: Text(bye ? 'تأهل مباشر' : (m['score1'] == null ? 'VS' : '${m['score1']} - ${m['score2']}'), style: T.num(15, color: C.cyan)),
        ),
        Expanded(child: Text('${m['n2'] ?? '—'}', style: T.body.copyWith(fontWeight: m['winner'] == m['p2'] && done ? FontWeight.w900 : FontWeight.w600, color: m['winner'] == m['p2'] && done ? C.green : C.text), textAlign: TextAlign.center)),
        if (!done && !bye && canManage) PHButton('نتيجة', kind: BtnKind.soft, onTap: () => _result(m)),
      ]),
    );
  }

  Future<void> _result(Map<String, Object?> m) async {
    final a = TextEditingController();
    final b = TextEditingController();
    await showGlassDialog<void>(
      context,
      builder: (d) => DialogShell(
        title: '${m['n1']} ضد ${m['n2']}',
        width: 420,
        child: Row(children: [
          Expanded(child: PHField(controller: a, label: m['n1'] as String? ?? '', number: true, autofocus: true)),
          const SizedBox(width: 12),
          Expanded(child: PHField(controller: b, label: m['n2'] as String? ?? '', number: true)),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
            try {
              await TournamentRepo.recordResult(m['id'] as int, int.tryParse(a.text) ?? 0, int.tryParse(b.text) ?? 0);
              if (_t?['mode'] == 'league') await TournamentRepo.finishLeagueIfDone(widget.tournamentId);
              if (d.mounted) Navigator.pop(d);
              await _load();
            } catch (e) {
              if (d.mounted) toast(d, e.toString().replaceFirst('Exception: ', ''), error: true);
            }
          }),
        ],
      ),
    );
    a.dispose();
    b.dispose();
  }

  Future<void> _addPlayer() async {
    final customers = await CustomerRepo.all();
    if (!mounted) return;
    final name = TextEditingController();
    int? cid;
    var paid = false;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: 'إضافة لاعب',
        width: 460,
        child: Column(children: [
          PHDropdown<int?>(label: 'عميل مسجّل (اختياري)', value: cid, items: [const DropdownMenuItem<int?>(value: null, child: Text('لاعب بدون ملف')), for (final c in customers) DropdownMenuItem<int?>(value: c['id'] as int, child: Text('${c['name']}'))], onChanged: (v) => set(() {
                cid = v;
                if (v != null) name.text = '${customers.firstWhere((c) => c['id'] == v)['name']}';
              })),
          const SizedBox(height: 12),
          PHField(controller: name, label: 'اسم اللاعب'),
          const SizedBox(height: 8),
          Row(children: [Expanded(child: Text('دفع رسوم الاشتراك', style: T.body)), Checkbox(value: paid, activeColor: C.electric, onChanged: (v) => set(() => paid = v ?? false))]),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('إضافة', icon: Icons.check_rounded, onTap: () async {
            if (name.text.trim().isEmpty) return;
            try {
              await TournamentRepo.addPlayer(widget.tournamentId, name.text.trim(), customerId: cid, paid: paid);
              if (d.mounted) Navigator.pop(d);
              await _load();
            } catch (e) {
              _err(e);
            }
          }),
        ],
      )),
    );
    name.dispose();
  }
}
