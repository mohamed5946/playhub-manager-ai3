import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/shift_repo.dart';
import '../../services/export_service.dart';

/// إدارة الورديات: فتح / إغلاق مع رصيد متوقع مقابل فعلي (القسم 11.3)
class ShiftsScreen extends ConsumerWidget {
  const ShiftsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = ref.watch(myShiftProvider).valueOrNull;
    ref.watch(revisionProvider);
    return ScreenPad(
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PageHeader('الورديات', subtitle: 'كل مقبوضات الدفع النقدي تُسجَّل على الوردية المفتوحة'),
          Staggered(
            index: 0,
            child: Glass(
              glow: mine == null ? C.amber : C.green,
              padding: const EdgeInsets.all(26),
              child: mine == null
                  ? Row(children: [
                      const Icon(Icons.lock_clock_rounded, size: 40, color: C.amber),
                      const SizedBox(width: 18),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('لا توجد وردية مفتوحة', style: T.h2),
                        Text('افتح وردية بالرصيد الافتتاحي لتبدأ تسجيل الدفع', style: T.small),
                      ])),
                      PHButton('فتح وردية', icon: Icons.play_arrow_rounded, kind: BtnKind.success, big: true, onTap: () => _open(context, ref)),
                    ])
                  : FutureBuilder<ShiftSummary>(
                      future: ShiftRepo.summary(mine['id'] as int),
                      builder: (c, s) {
                        final sm = s.data;
                        return Row(children: [
                          const Icon(Icons.timelapse_rounded, size: 40, color: C.green),
                          const SizedBox(width: 18),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('وردية مفتوحة منذ ${fmtDateTime(toI(mine['open_ts']))}', style: T.h2),
                            Text('الرصيد الافتتاحي ${egp(toD(mine['opening_balance']))}${sm == null ? '' : ' — المتوقع الآن ${egp(sm.expected)}'}', style: T.small),
                          ])),
                          PHButton('إغلاق الوردية', icon: Icons.stop_rounded, kind: BtnKind.danger, big: true, onTap: () => _close(context, ref, mine)),
                        ]);
                      },
                    ),
            ),
          ),
          const SizedBox(height: 28),
          Text('سجل الورديات', style: T.h3),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, Object?>>>(
            future: ShiftRepo.history(),
            builder: (c, s) {
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              return PHTable(
                flex: const [1.2, 1.8, 1.8, 1.2, 1.2, 1.2],
                headers: const ['الموظف', 'الفتح', 'الإغلاق', 'المتوقع', 'الفعلي', 'الفرق'],
                rows: [
                  for (final r in s.data!)
                    [
                      Text('${r['username']}', style: T.body),
                      Text(fmtDateTime(toI(r['open_ts'])), style: T.small.copyWith(color: C.text)),
                      Text(r['close_ts'] == null ? 'مفتوحة' : fmtDateTime(toI(r['close_ts'])), style: T.small.copyWith(color: r['close_ts'] == null ? C.green : C.text)),
                      Text(r['expected'] == null ? '-' : egp(toD(r['expected'])), style: T.num(14, w: FontWeight.w600)),
                      Text(r['actual'] == null ? '-' : egp(toD(r['actual'])), style: T.num(14, w: FontWeight.w600)),
                      Text(r['difference'] == null ? '-' : egp(toD(r['difference'])),
                          style: T.num(14, color: r['difference'] == null ? C.text2 : (toD(r['difference']).abs() < .01 ? C.green : C.red))),
                    ],
                ],
              );
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    // v1.3.6 — الافتتاح الافتراضي = رصيد الخزنة المرحَّل من الوردية السابقة.
    final expected = await ShiftRepo.safeBalance();
    final c = TextEditingController(text: _plainNumber(expected));
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final typed = double.tryParse(c.text) ?? 0;
        final short = expected > 0 && typed < expected - 0.009 ? expected - typed : 0.0;
        return DialogShell(
          title: 'فتح وردية',
          width: 420,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (expected > 0)
              Text('الرصيد المتوقع من الوردية السابقة: ${egp(expected)} — عدّ الدرج واكتب الفعلي.',
                  style: T.small.copyWith(color: C.text2)),
            if (expected > 0) const SizedBox(height: 12),
            PHField(controller: c, label: 'الرصيد الافتتاحي في الدرج (ج.م)', number: true, autofocus: true, onChanged: (_) => set(() {})),
            if (short > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('أقل من المتوقع بمقدار ${egp(short)} — سيظهر تحذير عجز حتى يُقرّه المالك.',
                    style: T.small.copyWith(color: C.amber)),
              ),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
          ]),
          actions: [
            PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx)),
            PHButton('فتح', icon: Icons.check_rounded, kind: BtnKind.success, onTap: () async {
              try {
                await ShiftRepo.open(ref.read(currentUserProvider)!.id, double.tryParse(c.text) ?? 0);
                bump(ref);
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                set(() => err = e.toString().replaceFirst('Exception: ', ''));
              }
            }),
          ],
        );
      }),
    );
    c.dispose();
  }

  /// رقم بلا كسور زائدة لحقل الإدخال (1000 لا «1000.0»).
  static String _plainNumber(double v) => v.truncateToDouble() == v ? v.toInt().toString() : v.toString();

  Future<void> _close(BuildContext context, WidgetRef ref, Map<String, Object?> shift) async {
    final open = (await ref.read(openSessionsProvider.future)).where((s) => s['user_id'] == shift['user_id'] && s['status'] != 'paid').toList();
    if (open.isNotEmpty && context.mounted) {
      final ok = await confirmDialog(context, 'جلسات قائمة', 'يوجد ${open.length} جلسة غير مسوّاة. الجلسات تستمر بعد إغلاق الوردية وتُسوّى على الوردية التالية. هل تريد المتابعة؟', ok: 'متابعة');
      if (!ok) return;
    }
    final sm = await ShiftRepo.summary(shift['id'] as int);
    if (!context.mounted) return;
    final actual = TextEditingController();
    final note = TextEditingController();
    await showGlassDialog<void>(
      context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final a = double.tryParse(actual.text);
        final diff = a == null ? null : a - sm.expected;
        return DialogShell(
          title: 'إغلاق الوردية',
          width: 480,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            KV('رصيد افتتاحي', Text(egp(sm.opening), style: T.num(15, w: FontWeight.w600))),
            KV('مقبوضات نقدية + إيداع', Text(egp(sm.cashIn + sm.deposits), style: T.num(15, color: C.green))),
            KV('مصروفات + استردادات + سحب', Text(egp(sm.expenses + sm.refunds + sm.withdrawals), style: T.num(15, color: C.red))),
            const Divider(color: C.line),
            KV('الرصيد المتوقع', Text(egp(sm.expected), style: T.num(20, color: C.cyan))),
            const SizedBox(height: 14),
            PHField(controller: actual, label: 'الرصيد الفعلي (عدّ الدرج)', number: true, autofocus: true, onChanged: (_) => set(() {})),
            const SizedBox(height: 12),
            if (diff != null)
              StatusPill(diff.abs() < .01 ? 'مطابق' : (diff > 0 ? 'زيادة ${egp(diff)}' : 'عجز ${egp(-diff)}'), diff.abs() < .01 ? C.green : C.red),
            const SizedBox(height: 12),
            PHField(controller: note, label: 'ملاحظات (اختياري)'),
          ]),
          actions: [
            PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx)),
            PHButton('إغلاق وطباعة التقرير', icon: Icons.print_rounded, kind: BtnKind.danger, onTap: a == null ? null : () async {
              await ShiftRepo.close(shift['id'] as int, a, note: note.text.trim().isEmpty ? null : note.text.trim());
              bump(ref);
              final p = await ExportService.printable('تقرير وردية', ['البند', 'القيمة'], [
                ['الموظف', ref.read(currentUserProvider)!.username],
                ['رصيد افتتاحي', egp(sm.opening)],
                ['مقبوضات نقدية', egp(sm.cashIn)],
                ['إيداع', egp(sm.deposits)],
                ['مصروفات', egp(sm.expenses)],
                ['استردادات', egp(sm.refunds)],
                ['سحب', egp(sm.withdrawals)],
                ['المتوقع', egp(sm.expected)],
                ['الفعلي', egp(a)],
                ['الفرق', egp(a - sm.expected)],
              ], subtitle: Settings.get('shop_name'));
              await ExportService.open(p);
              if (ctx.mounted) Navigator.pop(ctx);
            }),
          ],
        );
      }),
    );
    actual.dispose();
    note.dispose();
  }
}
