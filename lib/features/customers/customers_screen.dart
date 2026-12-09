import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/customer_repo.dart';
import '../../repos/session_repo.dart';

Color tierColor(int level) => switch (level) { 3 => C.violet, 2 => C.amber, 1 => C.text2, _ => const Color(0xFFCD8B5A) };

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});
  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('العملاء', subtitle: 'ملف اختياري: رصيد وباقات ونقاط ولاء وسجل جلسات', actions: [
          SizedBox(width: 280, child: PHField(label: 'بحث بالاسم أو الهاتف', icon: Icons.search_rounded, onChanged: (v) => setState(() => _q = v))),
          PHButton('عميل جديد', icon: Icons.person_add_rounded, onTap: () => editCustomer(context, ref, null)),
        ]),
        Expanded(
          child: FutureBuilder<List<Map<String, Object?>>>(
            future: CustomerRepo.all(q: _q),
            builder: (c, s) {
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              return SingleChildScrollView(
                child: PHTable(
                  flex: const [2, 1.4, 1.2, 1.2, 1.2, 1.2, .8],
                  headers: const ['الاسم', 'الهاتف', 'المستوى', 'النقاط', 'الرصيد', 'الإنفاق', ''],
                  rows: [
                    for (final r in s.data!)
                      [
                        Text('${r['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                        Text('${r['phone'] ?? '-'}', style: T.small.copyWith(color: C.text)),
                        Builder(builder: (_) {
                          final t = CustomerRepo.tierOf(toI(r['loyalty_points']));
                          return StatusPill(t.name, tierColor(t.level), icon: Icons.workspace_premium_rounded);
                        }),
                        Text(num0(toI(r['loyalty_points'])), style: T.num(14, w: FontWeight.w600)),
                        Text(egp(toD(r['balance'])), style: T.num(14, color: C.cyan)),
                        Text(egp(toD(r['total_spent'])), style: T.num(14, w: FontWeight.w600)),
                        Align(alignment: Alignment.centerLeft, child: IconBtn(Icons.chevron_left_rounded, onTap: () => showCustomer(context, ref, toI(r['id'])))),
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
}

Future<void> editCustomer(BuildContext context, WidgetRef ref, Map<String, Object?>? c) async {
  final name = TextEditingController(text: '${c?['name'] ?? ''}');
  final phone = TextEditingController(text: '${c?['phone'] ?? ''}');
  String? err;
  await showGlassDialog<void>(
    context,
    builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
      title: c == null ? 'عميل جديد' : 'تعديل عميل',
      width: 440,
      child: Column(children: [
        PHField(controller: name, label: 'الاسم', icon: Icons.person_rounded, autofocus: true),
        const SizedBox(height: 12),
        PHField(controller: phone, label: 'رقم الهاتف (اختياري)', icon: Icons.phone_rounded, keyboard: TextInputType.phone),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
      ]),
      actions: [
        PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
        PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
          if (name.text.trim().isEmpty) return set(() => err = 'اكتب الاسم');
          if (c == null) {
            await CustomerRepo.create(name.text, phone.text);
          } else {
            await CustomerRepo.update(c['id'] as int, name.text, phone.text);
          }
          bump(ref);
          if (d.mounted) Navigator.pop(d);
        }),
      ],
    )),
  );
  name.dispose();
  phone.dispose();
}

Future<void> showCustomer(BuildContext context, WidgetRef ref, int id) async {
  final c = await CustomerRepo.byId(id);
  if (c == null || !context.mounted) return;
  final sessions = await CustomerRepo.sessionsOf(id);
  final tx = await CustomerRepo.balanceTx(id);
  final pk = await CustomerRepo.activePackagesOf(id);
  if (!context.mounted) return;
  final user = ref.read(currentUserProvider)!;
  final tier = CustomerRepo.tierOf(toI(c['loyalty_points']));
  await showGlassDialog<void>(
    context,
    builder: (d) => DialogShell(
      title: '${c['name']}',
      subtitle: '${c['phone'] ?? 'بدون هاتف'} · عميل منذ ${fmtDate(toI(c['created_at']))}',
      width: 700,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 12, runSpacing: 12, children: [
          _mini('الرصيد', egp(toD(c['balance'])), C.cyan),
          _mini('نقاط الولاء', num0(toI(c['loyalty_points'])), tierColor(tier.level)),
          _mini('ساعات اللعب', fmtMinutes(toI(c['total_minutes'])), C.green),
          _mini('إجمالي الإنفاق', egp(toD(c['total_spent'])), C.violet),
        ]),
        const SizedBox(height: 20),
        Text('الباقات النشطة', style: T.h3),
        const SizedBox(height: 8),
        if (pk.isEmpty) Text('لا توجد باقات نشطة', style: T.small) else for (final p in pk) KV('${p['package_name']}', Text('متبقي ${fmtMinutes(toI(p['remaining_minutes']))}', style: T.num(14, color: C.cyan))),
        const SizedBox(height: 16),
        Text('آخر الجلسات', style: T.h3),
        const SizedBox(height: 8),
        if (sessions.isEmpty) Text('لا توجد جلسات', style: T.small) else for (final s in sessions.take(6)) KV('${fmtDateTime(toI(s['start_ts']))} — ${s['partition_name']}', Text('${fmtMinutes(toI(s['billed_minutes']))} · ${SType.label('${s['type']}')}', style: T.small.copyWith(color: C.text))),
        const SizedBox(height: 16),
        Text('حركات الرصيد', style: T.h3),
        const SizedBox(height: 8),
        if (tx.isEmpty) Text('لا توجد حركات', style: T.small) else for (final t in tx.take(6)) KV('${fmtDateTime(toI(t['ts']))} — ${t['note'] ?? t['kind']}', Text(egp(toD(t['amount'])), style: T.num(14, color: toD(t['amount']) >= 0 ? C.green : C.red))),
      ]),
      actions: [
        PHButton('تعديل', icon: Icons.edit_rounded, kind: BtnKind.soft, onTap: () async {
          Navigator.pop(d);
          await editCustomer(context, ref, c);
        }),
        if (Perm.isManager(user.role))
          PHButton('تسوية رصيد', icon: Icons.tune_rounded, kind: BtnKind.soft, onTap: () async {
            Navigator.pop(d);
            await _adjust(context, ref, c);
          }),
        PHButton('إغلاق', onTap: () => Navigator.pop(d)),
      ],
    ),
  );
}

Widget _mini(String l, String v, Color c) => Container(
      width: 150,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.withOpacity(.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: c.withOpacity(.3))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l, style: T.tiny), const SizedBox(height: 4), Text(v, style: T.num(18, color: c))]),
    );

Future<void> _adjust(BuildContext context, WidgetRef ref, Map<String, Object?> c) async {
  final amount = TextEditingController();
  final note = TextEditingController();
  String? err;
  await showGlassDialog<void>(
    context,
    builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
      title: 'تسوية رصيد ${c['name']}',
      subtitle: 'اكتب قيمة موجبة للإضافة أو سالبة للخصم — يُسجَّل في التدقيق',
      width: 440,
      child: Column(children: [
        TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true), style: T.body, decoration: const InputDecoration(labelText: 'القيمة (ج.م)')),
        const SizedBox(height: 12),
        PHField(controller: note, label: 'السبب (إلزامي)'),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
      ]),
      actions: [
        PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
        PHButton('تسجيل', onTap: () async {
          final v = double.tryParse(amount.text);
          if (v == null || v == 0) return set(() => err = 'اكتب قيمة صحيحة');
          if (note.text.trim().isEmpty) return set(() => err = 'اكتب السبب');
          try {
            await CustomerRepo.adjust(c['id'] as int, v, note.text.trim(), ref.read(currentUserProvider)!.id);
            bump(ref);
            if (d.mounted) Navigator.pop(d);
          } catch (e) {
            set(() => err = e.toString().replaceFirst('Exception: ', ''));
          }
        }),
      ],
    )),
  );
  amount.dispose();
  note.dispose();
}
