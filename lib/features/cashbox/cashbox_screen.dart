import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/shift_repo.dart';

String kindLabel(String k) => switch (k) {
      'receipt' => 'مقبوضات',
      'expense' => 'مصروف',
      'refund' => 'استرداد',
      'withdraw' => 'سحب',
      'deposit' => 'إيداع',
      _ => k,
    };

/// الخزنة: حركات الوردية الحالية والمصروفات
class CashboxScreen extends ConsumerWidget {
  const CashboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shiftAsync = ref.watch(myShiftProvider);
    final user = ref.watch(currentUserProvider)!;
    ref.watch(revisionProvider);
    return ScreenPad(
      child: shiftAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(icon: Icons.error_rounded, title: '$e'),
        data: (shift) {
          if (shift == null) {
            // v1.3.6 — الخزنة ثابتة عبر الورديات: بلا وردية مفتوحة تُعرض
            // الخزنة نفسها، وتُسجَّل الحركات عليها مباشرة.
            return _safeView(context, ref);
          }
          final id = shift['id'] as int;
          return FutureBuilder(
            future: Future.wait([ShiftRepo.summary(id), ShiftRepo.movements(id)]),
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final sm = snap.data![0] as ShiftSummary;
              final mv = snap.data![1] as List<Map<String, Object?>>;
              return SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PageHeader('الخزنة', subtitle: 'وردية ${user.username} منذ ${fmtDateTime(toI(shift['open_ts']))}', actions: [
                    if (Perm.expense(user.role)) PHButton('مصروف', icon: Icons.remove_circle_rounded, kind: BtnKind.soft, onTap: () => _move(context, ref, id, 'expense')),
                    PHButton('إيداع', icon: Icons.add_circle_rounded, kind: BtnKind.soft, onTap: () => _move(context, ref, id, 'deposit')),
                    if (Perm.isManager(user.role)) PHButton('سحب', icon: Icons.output_rounded, kind: BtnKind.soft, onTap: () => _move(context, ref, id, 'withdraw')),
                  ]),
                  Wrap(spacing: 18, runSpacing: 18, children: [
                    _tile(0, 'الرصيد المتوقع', sm.expected, Icons.account_balance_wallet_rounded, C.cyan),
                    _tile(1, 'مقبوضات نقدية', sm.cashIn, Icons.south_west_rounded, C.green),
                    _tile(2, 'مصروفات', sm.expenses, Icons.north_east_rounded, C.red),
                    _tile(3, 'استردادات وسحب', sm.refunds + sm.withdrawals, Icons.undo_rounded, C.amber),
                  ]),
                  const SizedBox(height: 24),
                  Text('حركات الوردية', style: T.h3),
                  const SizedBox(height: 12),
                  PHTable(
                    flex: const [1, 1.2, 3, 1.2],
                    headers: const ['الوقت', 'النوع', 'البيان', 'المبلغ'],
                    rows: [
                      for (final m in mv)
                        [
                          Text(fmtTime(toI(m['ts'])), style: T.num(14, w: FontWeight.w600)),
                          StatusPill(kindLabel('${m['kind']}'), (m['kind'] == 'receipt' || m['kind'] == 'deposit') ? C.green : C.amber),
                          Text('${m['note'] ?? ''}', style: T.small.copyWith(color: C.text)),
                          Text(egp(toD(m['amount'])), style: T.num(14, color: (m['kind'] == 'receipt' || m['kind'] == 'deposit') ? C.green : C.red)),
                        ],
                    ],
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }

  /// الخزنة الثابتة بلا وردية مفتوحة (v1.3.6): الرصيد المرحَّل من آخر
  /// وردية مغلقة + حركاتها، مع تسجيل مصروف/إيداع/سحب عليها مباشرة —
  /// فالمصروف لا يضيع أبدًا لعدم وجود وردية مفتوحة.
  Widget _safeView(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider)!;
    ref.watch(revisionProvider);
    return FutureBuilder(
      future: Future.wait([ShiftRepo.safeBalance(), ShiftRepo.safeMovements()]),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final balance = snap.data![0] as double;
        final mv = snap.data![1] as List<Map<String, Object?>>;
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PageHeader('الخزنة', subtitle: 'الخزنة الثابتة (درج المكتب) — بلا وردية مفتوحة', actions: [
              if (Perm.expense(user.role))
                PHButton('مصروف', icon: Icons.remove_circle_rounded, kind: BtnKind.soft, onTap: () => _move(context, ref, null, 'expense')),
              PHButton('إيداع', icon: Icons.add_circle_rounded, kind: BtnKind.soft, onTap: () => _move(context, ref, null, 'deposit')),
              if (Perm.isManager(user.role))
                PHButton('سحب', icon: Icons.output_rounded, kind: BtnKind.soft, onTap: () => _move(context, ref, null, 'withdraw')),
            ]),
            _tile(0, 'رصيد الخزنة', balance, Icons.account_balance_wallet_rounded, C.cyan),
            const SizedBox(height: 24),
            Text('حركات الخزنة (بلا وردية)', style: T.h3),
            const SizedBox(height: 12),
            mv.isEmpty
                ? Text('لا توجد حركات بعد — تُسجَّل المصروفات هنا حتى بلا وردية مفتوحة.', style: T.small)
                : PHTable(
                    flex: const [1, 1.2, 3, 1.2],
                    headers: const ['الوقت', 'النوع', 'البيان', 'المبلغ'],
                    rows: [
                      for (final m in mv)
                        [
                          Text(fmtTime(toI(m['ts'])), style: T.num(14, w: FontWeight.w600)),
                          StatusPill(kindLabel('${m['kind']}'), (m['kind'] == 'receipt' || m['kind'] == 'deposit') ? C.green : C.amber),
                          Text('${m['note'] ?? ''}', style: T.small.copyWith(color: C.text)),
                          Text(egp(toD(m['amount'])), style: T.num(14, color: (m['kind'] == 'receipt' || m['kind'] == 'deposit') ? C.green : C.red)),
                        ],
                    ],
                  ),
          ]),
        );
      },
    );
  }

  Widget _tile(int i, String label, double v, IconData icon, Color c) => Staggered(
        index: i,
        child: SizedBox(width: 250, child: StatTile(label: label, icon: icon, color: c, value: CountUp(value: v, style: T.num(28), format: egp))),
      );

  Future<void> _move(BuildContext context, WidgetRef ref, int? shiftId, String kind) async {
    final amount = TextEditingController();
    final note = TextEditingController();
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        return DialogShell(
          title: kindLabel(kind),
          width: 440,
          child: Column(children: [
            PHField(controller: amount, label: 'المبلغ (ج.م)', number: true, autofocus: true),
            const SizedBox(height: 12),
            PHField(controller: note, label: kind == 'expense' ? 'بيان المصروف (إلزامي)' : 'ملاحظة'),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
          ]),
          actions: [
            PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
            PHButton('تسجيل', icon: Icons.check_rounded, onTap: () async {
              try {
                final a = double.tryParse(amount.text) ?? 0;
                if (kind == 'expense' && note.text.trim().isEmpty) throw Exception('اكتب بيان المصروف');
                if (shiftId != null) {
                  await ShiftRepo.addMovement(shiftId, kind, a, ref.read(currentUserProvider)!.id, note: note.text.trim());
                } else {
                  // v1.3.6 — بلا وردية مفتوحة: الحركة على الخزنة الثابتة.
                  await ShiftRepo.recordMovement(kind: kind, amount: a, userId: ref.read(currentUserProvider)!.id, note: note.text.trim());
                }
                bump(ref);
                if (c.mounted) Navigator.pop(c);
              } catch (e) {
                set(() => err = e.toString().replaceFirst('Exception: ', ''));
              }
            }),
          ],
        );
      }),
    );
    amount.dispose();
    note.dispose();
  }
}
