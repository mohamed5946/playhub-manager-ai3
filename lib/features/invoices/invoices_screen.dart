import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/session_repo.dart';
import '../../services/export_service.dart';

String methodLabel(String m) => switch (m) {
      'cash' => 'نقدي',
      'electronic' => 'إلكتروني',
      'mixed' => 'مختلط',
      'balance' => 'من الرصيد',
      'free' => 'بدون دفع',
      _ => m,
    };

class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key});
  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
  int _days = 1; // 1 = اليوم، 7، 30، 0 = الكل

  Future<List<Map<String, Object?>>> _load() {
    final now = DateTime.now();
    final from = _days == 0 ? null : startOfDay(now.subtract(Duration(days: _days - 1)));
    return SessionRepo.invoices(fromMs: from, toMs: endOfDay(now));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('الفواتير', subtitle: 'لا تُحذف الفواتير المكتملة — الاسترداد يُسجَّل في الخزنة وسجل التدقيق', actions: [
          Seg<int>(items: const [(1, 'اليوم'), (7, '7 أيام'), (30, '30 يوم'), (0, 'الكل')], value: _days, onChanged: (v) => setState(() => _days = v)),
        ]),
        Expanded(
          child: FutureBuilder<List<Map<String, Object?>>>(
            future: _load(),
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final rows = snap.data!;
              return SingleChildScrollView(
                child: PHTable(
                  flex: const [.8, 1.6, 1.4, 1.4, 1.2, 1.1, 1.1, 1],
                  headers: const ['#', 'التاريخ', 'الغرفة', 'العميل', 'الإجمالي', 'الدفع', 'الكاشير', ''],
                  rows: [
                    for (final r in rows)
                      [
                        Text('${r['id']}', style: T.num(14, w: FontWeight.w600)),
                        Text(fmtDateTime(toI(r['created_at'])), style: T.small.copyWith(color: C.text)),
                        Text('${r['partition_name'] ?? (r['session_id'] != null ? 'بيع مباشر' : '-')}', style: T.small.copyWith(color: C.text)),
                        Text('${r['customer_name'] ?? '-'}', style: T.small.copyWith(color: C.text)),
                        Row(children: [
                          Text(egp(toD(r['total'])), style: T.num(14, color: C.cyan)),
                          if (toD(r['refunded']) > 0) ...[const SizedBox(width: 6), const Icon(Icons.undo_rounded, size: 14, color: C.amber)],
                        ]),
                        Text(methodLabel('${r['method']}'), style: T.small),
                        Text('${r['staff'] ?? ''}', style: T.small),
                        Align(alignment: Alignment.centerLeft, child: IconBtn(Icons.visibility_rounded, tooltip: 'عرض', onTap: () => _detail(r))),
                      ],
                  ],
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Future<void> _detail(Map<String, Object?> inv) async {
    final items = inv['session_id'] == null ? <Map<String, Object?>>[] : await SessionRepo.items(toI(inv['session_id']));
    if (!mounted) return;
    final user = ref.read(currentUserProvider)!;
    await showGlassDialog<void>(
      context,
      builder: (c) => DialogShell(
        title: 'فاتورة #${inv['id']}',
        subtitle: fmtDateTime(toI(inv['created_at'])),
        width: 500,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (toD(inv['play_amount']) > 0) KV('وقت اللعب', Text(egp(toD(inv['play_amount'])), style: T.num(15, w: FontWeight.w700))),
          for (final i in items) KV('${i['name']} × ${num2(toD(i['qty']))}', Text(egp(toD(i['price']) * toD(i['qty'])), style: T.num(15, w: FontWeight.w600))),
          if (toD(inv['discount']) > 0) KV('خصم (${inv['discount_reason'] ?? ''})', Text('- ${egp(toD(inv['discount']))}', style: T.num(15, color: C.amber))),
          const Divider(color: C.line),
          KV('الإجمالي', Text(egp(toD(inv['total'])), style: T.num(20, color: C.cyan))),
          KV('طريقة الدفع', Text(methodLabel('${inv['method']}'), style: T.body)),
          if (toD(inv['refunded']) > 0) KV('مُسترد', Text(egp(toD(inv['refunded'])), style: T.num(15, color: C.amber))),
        ]),
        actions: [
          PHButton('طباعة', icon: Icons.print_rounded, kind: BtnKind.soft, onTap: () async {
            final rows = <List<Object?>>[
              if (toD(inv['play_amount']) > 0) ['وقت اللعب', '', egp(toD(inv['play_amount']))],
              for (final i in items) [i['name'], 'x${num2(toD(i['qty']))}', egp(toD(i['price']) * toD(i['qty']))],
              if (toD(inv['discount']) > 0) ['خصم', '${inv['discount_reason'] ?? ''}', '- ${egp(toD(inv['discount']))}'],
              ['الإجمالي', methodLabel('${inv['method']}'), egp(toD(inv['total']))],
            ];
            final p = await ExportService.printable('فاتورة #${inv['id']}', ['البند', 'تفاصيل', 'المبلغ'], rows, subtitle: '${Settings.get('shop_name')} — ${fmtDateTime(toI(inv['created_at']))}');
            await ExportService.open(p);
          }),
          if (Perm.refund(user.role) && toD(inv['total']) - toD(inv['refunded']) > 0)
            PHButton('استرداد', icon: Icons.undo_rounded, kind: BtnKind.danger, onTap: () async {
              Navigator.pop(c);
              await _refund(inv);
            }),
          PHButton('إغلاق', onTap: () => Navigator.pop(c)),
        ],
      ),
    );
  }

  Future<void> _refund(Map<String, Object?> inv) async {
    final amount = TextEditingController(text: num2(toD(inv['total']) - toD(inv['refunded'])));
    final reason = TextEditingController();
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        return DialogShell(
          title: 'استرداد فاتورة #${inv['id']}',
          width: 440,
          child: Column(children: [
            PHField(controller: amount, label: 'مبلغ الاسترداد', number: true),
            const SizedBox(height: 12),
            PHField(controller: reason, label: 'السبب (إلزامي)'),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
          ]),
          actions: [
            PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
            PHButton('تأكيد الاسترداد', kind: BtnKind.danger, onTap: () async {
              try {
                if (reason.text.trim().isEmpty) throw Exception('اكتب سبب الاسترداد');
                await SessionRepo.refund(toI(inv['id']), double.tryParse(amount.text) ?? 0, reason.text.trim(), ref.read(currentUserProvider)!.id);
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
    reason.dispose();
  }
}

