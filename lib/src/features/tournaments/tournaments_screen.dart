import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/blurred_dialog.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/staggered_list.dart';
import '../../core/widgets/western_date_picker.dart';
import '../../data/models/tournament.dart';
import '../../providers.dart';
import '../../core/widgets/gradient_button.dart';

/// شاشة البطولات — إنشاء بطولة (اسم، لعبة، رسوم اشتراك، عدد مشاركين،
/// موعد) وإدارة مشاركيها وتحصيل رسومهم وحالة البطولة.
class TournamentsScreen extends ConsumerWidget {
  const TournamentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tournaments = ref.watch(_tournamentsProvider);

    return AppBackground(
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
            child: Row(
              children: <Widget>[
                const Expanded(
                  child: SectionHeader(
                    title: 'البطولات',
                    icon: Icons.emoji_events_outlined,
                  ),
                ),
                IconButton(
                  tooltip: 'بطولة جديدة',
                  onPressed: () => _openCreateDialog(context, ref),
                  icon: const Icon(Icons.add_circle_outline),
                  color: AppColors.primaryLight,
                ),
              ],
            ),
          ),
          Expanded(
            child: tournaments.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => EmptyState(
                icon: Icons.error_outline,
                title: 'تعذّر تحميل البطولات',
                message: error.toString(),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return EmptyState(
                    icon: Icons.emoji_events_outlined,
                    title: 'لا توجد بطولات بعد',
                    message: 'أنشئ أول بطولة من زر + بالأعلى.',
                    action: FilledButton.icon(
                      onPressed: () => _openCreateDialog(context, ref),
                      icon: const Icon(Icons.add, size: 19),
                      label: const Text('بطولة جديدة'),
                    ),
                  );
                }
                return StaggeredListView(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 40),
                  itemCount: list.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _TournamentCard(tournament: list[index]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openCreateDialog(BuildContext context, WidgetRef ref) async {
    await showBlurredDialog<void>(
      context: context,
      builder: (_) => const _CreateTournamentDialog(),
    );
    ref.invalidate(_tournamentsProvider);
  }
}

final _tournamentsProvider = FutureProvider<List<Tournament>>(
  (Ref ref) => ref.watch(tournamentRepositoryProvider).listAll(),
);

Color _statusColor(TournamentStatus status) {
  switch (status) {
    case TournamentStatus.upcoming:
      return AppColors.primaryLight;
    case TournamentStatus.running:
      return AppColors.success;
    case TournamentStatus.finished:
      return AppColors.textSecondary;
    case TournamentStatus.cancelled:
      return AppColors.danger;
  }
}

class _TournamentCard extends ConsumerWidget {
  const _TournamentCard({required this.tournament});

  final Tournament tournament;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countAsync =
        ref.watch(_participantCountProvider(tournament.id));
    return GlassCard(
      onTap: () => _openDetail(context, ref),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: AppColors.warning.withOpacity(0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.emoji_events_outlined,
              size: 19,
              color: AppColors.warning,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  tournament.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${tournament.game} • رسوم الاشتراك ${Money.format(tournament.entryFee)}',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                countAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, __) => const SizedBox.shrink(),
                  data: (count) => Text(
                    'المشاركون: $count من ${tournament.maxParticipants}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: _statusColor(tournament.status).withOpacity(0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              tournament.status.label,
              style: TextStyle(
                color: _statusColor(tournament.status),
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openDetail(BuildContext context, WidgetRef ref) async {
    await showBlurredDialog<void>(
      context: context,
      builder: (_) => _TournamentDetailDialog(tournament: tournament),
    );
    ref.invalidate(_tournamentsProvider);
  }
}

final _participantCountProvider =
    FutureProvider.family<int, int>((Ref ref, int tournamentId) {
  return ref.watch(tournamentRepositoryProvider).participantCount(tournamentId);
});

class _CreateTournamentDialog extends ConsumerStatefulWidget {
  const _CreateTournamentDialog();

  @override
  ConsumerState<_CreateTournamentDialog> createState() =>
      _CreateTournamentDialogState();
}

class _CreateTournamentDialogState
    extends ConsumerState<_CreateTournamentDialog> {
  final _name = TextEditingController();
  final _game = TextEditingController(text: 'FC 25');
  final _fee = TextEditingController();
  final _max = TextEditingController(text: '16');
  DateTime? _startAt;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _game.dispose();
    _fee.dispose();
    _max.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'اسم البطولة مطلوب');
      return;
    }
    if (_game.text.trim().isEmpty) {
      setState(() => _error = 'اسم اللعبة مطلوب');
      return;
    }
    final fee = _fee.text.trim().isEmpty
        ? 0
        : Money.parsePiasters(_fee.text);
    if (fee == null || fee < 0) {
      setState(() => _error = 'رسوم الدخول غير صالحة');
      return;
    }
    final max = int.tryParse(_max.text.trim()) ?? 0;
    if (max <= 0) {
      setState(() => _error = 'العدد الأقصى للمشاركين يجب أن يكون أكبر من صفر');
      return;
    }
    setState(() => _busy = true);
    await ref.read(tournamentRepositoryProvider).create(
          name: _name.text,
          game: _game.text,
          entryFee: fee,
          maxParticipants: max,
          startAt: _startAt,
        );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('بطولة جديدة'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'اسم البطولة'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _game,
              decoration: const InputDecoration(labelText: 'اللعبة'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _fee,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'رسوم الاشتراك (EGP)',
                hintText: '0',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _max,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'العدد الأقصى للمشاركين',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _startAt == null
                        ? 'الموعد: غير محدد'
                        : 'الموعد: ${_startAt!.day}/${_startAt!.month}/${_startAt!.year}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    final picked = await showWesternDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(
                        const Duration(days: 365),
                      ),
                    );
                    if (picked != null) {
                      setState(() => _startAt = picked);
                    }
                  },
                  child: const Text('اختيار الموعد'),
                ),
              ],
            ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 13,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        GradientButton(
          compact: true,
          onPressed: _busy ? null : _save,
          isLoading: _busy,
          child: const Text('إنشاء'),
        ),
      ],
    );
  }
}

class _TournamentDetailDialog extends ConsumerStatefulWidget {
  const _TournamentDetailDialog({required this.tournament});

  final Tournament tournament;

  @override
  ConsumerState<_TournamentDetailDialog> createState() =>
      _TournamentDetailDialogState();
}

class _TournamentDetailDialogState
    extends ConsumerState<_TournamentDetailDialog> {
  final _playerName = TextEditingController();
  bool _playerPaid = false;
  late TournamentStatus _status;

  @override
  void initState() {
    super.initState();
    _status = widget.tournament.status;
  }

  @override
  void dispose() {
    _playerName.dispose();
    super.dispose();
  }

  Future<void> _addParticipant() async {
    if (_playerName.text.trim().isEmpty) {
      return;
    }
    final count = await ref
        .read(tournamentRepositoryProvider)
        .participantCount(widget.tournament.id);
    if (count >= widget.tournament.maxParticipants) {
      if (mounted) {
        showToast(context, 'وصلت البطولة للعدد الأقصى',
            type: AppToastType.warning);
      }
      return;
    }
    await ref.read(tournamentRepositoryProvider).addParticipant(
          tournamentId: widget.tournament.id,
          playerName: _playerName.text,
          paid: _playerPaid,
        );
    _playerName.clear();
    setState(() => _playerPaid = false);
    ref.invalidate(_participantsProvider(widget.tournament.id));
    ref.invalidate(_participantCountProvider(widget.tournament.id));
  }

  Future<void> _setStatus(TournamentStatus status) async {
    await ref
        .read(tournamentRepositoryProvider)
        .setStatus(widget.tournament.id, status);
    setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) {
    final participants =
        ref.watch(_participantsProvider(widget.tournament.id));
    final collected = participants.valueOrNull
            ?.where((participant) => participant.paid)
            .length ??
        0;
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.tournament.name,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: _statusColor(_status).withOpacity(0.14),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _status.label,
                      style: TextStyle(
                        color: _statusColor(_status),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.tournament.game} • رسوم الاشتراك ${Money.format(widget.tournament.entryFee)} • دفع الرسوم: $collected مشارك',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  if (_status == TournamentStatus.upcoming)
                    FilledButton(
                      onPressed: () =>
                          _setStatus(TournamentStatus.running),
                      child: const Text('بدء البطولة'),
                    ),
                  if (_status == TournamentStatus.running)
                    FilledButton(
                      onPressed: () =>
                          _setStatus(TournamentStatus.finished),
                      child: const Text('إنهاء البطولة'),
                    ),
                  if (_status == TournamentStatus.upcoming ||
                      _status == TournamentStatus.running)
                    OutlinedButton(
                      onPressed: () =>
                          _setStatus(TournamentStatus.cancelled),
                      child: const Text('إلغاء البطولة'),
                    ),
                  if (_status == TournamentStatus.finished ||
                      _status == TournamentStatus.cancelled)
                    OutlinedButton(
                      onPressed: () async {
                        await ref
                            .read(tournamentRepositoryProvider)
                            .delete(widget.tournament.id);
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                      child: const Text('حذف البطولة'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'المشاركون',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _playerName,
                      decoration: const InputDecoration(
                        labelText: 'اسم اللاعب',
                        isDense: true,
                      ),
                      onSubmitted: (_) => _addParticipant(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Checkbox(
                        value: _playerPaid,
                        onChanged: (value) =>
                            setState(() => _playerPaid = value ?? false),
                      ),
                      const Text(
                        'دفع',
                        style: TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'إضافة مشارك',
                    onPressed: _addParticipant,
                    icon: const Icon(Icons.add_circle_outline),
                    color: AppColors.primaryLight,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: participants.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => Text(
                    'تعذّر تحميل المشاركين: $error',
                    style: const TextStyle(color: AppColors.danger),
                  ),
                  data: (list) {
                    if (list.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'لا يوجد مشاركون بعد.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.textDisabled,
                            fontSize: 13,
                          ),
                        ),
                      );
                    }
                    return ListView.builder(
                      shrinkWrap: true,
                      itemCount: list.length,
                      itemBuilder: (context, index) {
                        final participant = list[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor:
                                AppColors.primary.withOpacity(0.16),
                            child: Text(
                              '${index + 1}',
                              style: const TextStyle(
                                color: AppColors.primaryLight,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          title: Text(participant.playerName),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Checkbox(
                                    value: participant.paid,
                                    onChanged: (value) async {
                                      await ref
                                          .read(tournamentRepositoryProvider)
                                          .setParticipantPaid(
                                            participant.id,
                                            value ?? false,
                                          );
                                      ref.invalidate(
                                        _participantsProvider(
                                          widget.tournament.id,
                                        ),
                                      );
                                    },
                                  ),
                                  const Text(
                                    'دفع',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ],
                              ),
                              IconButton(
                                tooltip: 'إزالة',
                                onPressed: () async {
                                  await ref
                                      .read(tournamentRepositoryProvider)
                                      .removeParticipant(participant.id);
                                  ref.invalidate(
                                    _participantsProvider(
                                      widget.tournament.id,
                                    ),
                                  );
                                  ref.invalidate(
                                    _participantCountProvider(
                                      widget.tournament.id,
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 19,
                                ),
                                color: AppColors.danger,
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('إغلاق'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final _participantsProvider =
    FutureProvider.family<List<TournamentParticipant>, int>(
  (Ref ref, int tournamentId) {
    return ref.watch(tournamentRepositoryProvider).listParticipants(
          tournamentId,
        );
  },
);
