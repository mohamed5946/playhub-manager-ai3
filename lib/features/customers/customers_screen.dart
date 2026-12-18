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
              final searching = _q.trim().isNotEmpty;
              return SingleChildScrollView(
                child: PHTable(
                  // عمود الاسم أوسع، والاسم الطويل يلفّ على سطرين بدل ما يتقص بنقط.
                  flex: const [2.6, 1.4, 1.2, 1.2, 1.2, 1.2, .8],
                  headers: const ['الاسم', 'الهاتف', 'المستوى', 'النقاط', 'الرصيد', 'الإنفاق', ''],
                  emptyTitle: searching ? 'لا نتائج للبحث' : 'لا يوجد عملاء بعد',
                  emptyHint: searching
                      ? 'جرّب اسمًا أو رقم هاتف آخر، أو أضف العميل جديدًا'
                      : 'أضف أول عميل عشان تتابع رصيده وباقاته ونقاط ولائه وسجل جلساته',
                  emptyActionLabel: 'عميل جديد',
                  onEmptyAction: () => editCustomer(context, ref, null),
                  // الضغط على صف العميل كله يفتح ملفه (مش السهم بس).
                  onRowTap: (i) => showCustomer(context, ref, toI(s.data![i]['id'])),
                  rows: [
                    for (final r in s.data!)
                      [
                        Text('${r['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700), softWrap: true),
                        Text('${r['phone'] ?? '-'}', style: T.small.copyWith(color: C.text), softWrap: true),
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
  // dispose بعد أنيميشن القفل، وإلا الحقل المركّز يرمي used-after-dispose.
  Future.delayed(const Duration(milliseconds: 400), () { name.dispose(); phone.dispose(); });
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
      subtitle: '${c['phone'] ?? 'بدون هاتف'} · مستوى ${tier.name} · عميل منذ ${fmtDate(toI(c['created_at']))}',
      width: 700,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 12, runSpacing: 12, children: [
          _mini('الرصيد', egp(toD(c['balance'])), C.cyan),
          _mini('نقاط الولاء (${tier.name})', num0(toI(c['loyalty_points'])), tierColor(tier.level)),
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
        if (Perm.isManager(user.role))
          // «حذف» قصيرة عشان صف أزرار الملف ما يفيضش عن عرض النافذة؛
          // التأكيد اللي بعدها عنوانه وزرّه «حذف العميل» كاملين.
          PHButton('حذف', icon: Icons.delete_rounded, kind: BtnKind.danger, onTap: () async {
            Navigator.pop(d);
            await _deleteCustomer(context, ref, c);
          }),
        PHButton('إغلاق', onTap: () => Navigator.pop(d)),
      ],
    ),
  );
}

/// حذف عميل بتأكيد واضح (v1.3.7): النص يقول ما سيحدث فعلًا —
/// له سجل = أرشفة (يختفي ويبقى سجله للتقارير)، بلا سجل = حذف نهائي.
/// الرصيد الموجب/الباقة النشطة/الجلسة المفتوحة تمنع الحذف برسالة صريحة.
Future<void> _deleteCustomer(BuildContext context, WidgetRef ref, Map<String, Object?> c) async {
  final pts = toI(c['loyalty_points']);
  final ok = await confirmDialog(
    context,
    'حذف العميل «${c['name']}»؟',
    'سيختفي العميل من كل القوائم فورًا ولا يمكن التراجع من البرنامج. '
    'لو له جلسات أو فواتير أو حركات سابقة سيُؤرشَف بدل الحذف النهائي حفاظًا على التقارير، '
    'ولو لم يُستخدم أبدًا سيُحذف نهائيًا.'
    '${pts > 0 ? ' نقاط ولائه الحالية ${num0(pts)} نقطة ستضيع مع الحذف.' : ''} '
    'لو له رصيد أو باقة نشطة أو جلسة مفتوحة سيُرفض الحذف حتى تُسوّى. يُسجَّل الحذف في سجل التدقيق.',
    ok: 'حذف العميل',
    danger: true,
  );
  if (!ok || !context.mounted) return;
  try {
    final r = await CustomerRepo.deleteOrArchive(toI(c['id']));
    bump(ref);
    if (context.mounted) {
      toast(context, r == 'archived' ? 'تمت أرشفة العميل «${c['name']}» — سجله محفوظ للتقارير' : 'تم حذف العميل «${c['name']}» نهائيًا');
    }
  } catch (e) {
    if (context.mounted) toast(context, e.toString().replaceFirst('Exception: ', ''), error: true);
  }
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
  Future.delayed(const Duration(milliseconds: 400), () { amount.dispose(); note.dispose(); });
}
