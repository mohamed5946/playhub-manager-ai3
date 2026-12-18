import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/customer_repo.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX;

String pkgKindLabel(String k) => switch (k) {
      'hours' => 'ساعات',
      'cash' => 'نقدية',
      'vip' => kLabelVipF,
      'limited' => 'محددة الصلاحية',
      'gift' => 'هدايا',
      'prepaid' => 'رصيد مدفوع مسبقًا',
      'promo' => 'رصيد ترويجي',
      _ => k,
    };

/// الباقات والرصيد المدفوع مسبقًا (القسم 8)
class PackagesScreen extends ConsumerStatefulWidget {
  const PackagesScreen({super.key});
  @override
  ConsumerState<PackagesScreen> createState() => _PackagesScreenState();
}

class _PackagesScreenState extends ConsumerState<PackagesScreen> {
  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final user = ref.watch(currentUserProvider)!;
    return ScreenPad(
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageHeader('الباقات والرصيد', subtitle: 'بيع باقات وشحن رصيد — كل حركة مسجّلة، ولا رصيد سالب', actions: [
            PHButton('شحن رصيد', icon: Icons.add_card_rounded, kind: BtnKind.soft, onTap: () => _topUp(context)),
            if (Perm.managePackages(user.role)) PHButton('باقة جديدة', icon: Icons.add_rounded, onTap: () => _newPackage(context)),
          ]),
          FutureBuilder<List<Map<String, Object?>>>(
            future: CustomerRepo.packages(),
            builder: (c, s) {
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              if (s.data!.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(40),
                  child: EmptyState(
                    icon: Icons.card_giftcard_rounded,
                    title: 'لا توجد باقات بعد',
                    hint: Perm.managePackages(user.role)
                        ? 'أنشئ أول باقة (ساعات أو رصيد) ثم بعها لعميل من هنا'
                        : 'الباقات ينشئها المدير — ستظهر هنا فور إضافتها',
                    actionLabel: Perm.managePackages(user.role) ? 'باقة جديدة' : null,
                    onAction: Perm.managePackages(user.role) ? () => _newPackage(context) : null,
                  ),
                );
              }
              return Wrap(spacing: 18, runSpacing: 18, children: [
                for (int i = 0; i < s.data!.length; i++)
                  Staggered(index: i, child: _PackageCard(pkg: s.data![i], canManage: Perm.managePackages(user.role), onSell: () => _sell(context, s.data![i]), onDelete: () => _deletePackage(context, s.data![i]))),
              ]);
            },
          ),
          const SizedBox(height: 24),
          Text('باقات العملاء', style: T.h3),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, Object?>>>(
            future: CustomerRepo.allCustomerPackages(),
            builder: (c, s) {
              if (!s.hasData) return const SizedBox();
              return PHTable(
                // اسما العميل والباقة في عمودين أوسع ويلفّان بدل القص بنقط.
                flex: const [2.2, 2.2, 1.2, 1.4, 1],
                headers: const ['العميل', 'الباقة', 'المتبقي', 'الصلاحية', 'الحالة'],
                emptyTitle: 'لم تُبع أي باقة بعد',
                emptyHint: 'بع باقة لعميل من البطاقات بالأعلى، وستظهر هنا بمتبقيها وصلاحيتها',
                rows: [
                  for (final r in s.data!)
                    [
                      Text('${r['customer_name']}', style: T.body, softWrap: true),
                      Text('${r['package_name']}', style: T.small.copyWith(color: C.text), softWrap: true),
                      Text(fmtMinutes(toI(r['remaining_minutes'])), style: T.num(14, color: C.cyan)),
                      Text(r['expires_at'] == null ? 'مفتوحة' : fmtDate(toI(r['expires_at'])), style: T.small),
                      StatusPill(r['status'] == 'active' ? 'نشطة' : 'مستهلكة', r['status'] == 'active' ? C.green : C.text3),
                    ],
                ],
              );
            },
          ),
        ]),
      ),
    );
  }

  Future<int?> _pickCustomer(BuildContext context, String title) async {
    final customers = await CustomerRepo.all();
    if (!context.mounted) return null;
    int? sel;
    return showGlassDialog<int>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: title,
        width: 440,
        child: PHDropdown<int?>(
          label: 'العميل',
          value: sel,
          items: [for (final c in customers) DropdownMenuItem<int?>(value: c['id'] as int, child: Text('${c['name']}'))],
          onChanged: (v) => set(() => sel = v),
        ),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('متابعة', onTap: sel == null ? null : () => Navigator.pop(d, sel)),
        ],
      )),
    );
  }

  Future<void> _sell(BuildContext context, Map<String, Object?> pkg) async {
    final cid = await _pickCustomer(context, 'بيع باقة «${pkg['name']}»');
    if (cid == null || !context.mounted) return;
    // تأكيد قبل البيع: اسم العميل ورقمه + الباقة والسعر — البيع يُسجَّل على هذا العميل.
    final customer = await CustomerRepo.byId(cid);
    if (!context.mounted) return;
    final confirmed = await showGlassDialog<bool>(
      context,
      builder: (d) => DialogShell(
        title: 'تأكيد بيع الباقة',
        width: 440,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('العميل: ${customer?['name'] ?? ''}', style: T.h3),
          const SizedBox(height: 8),
          Text('الهاتف: ${customer?['phone'] ?? '—'}', style: T.body),
          const SizedBox(height: 8),
          Text('الباقة: ${pkg['name']} — ${egp(toD(pkg['price']))}', style: T.body),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d, false)),
          PHButton('تأكيد البيع', icon: Icons.check_rounded, kind: BtnKind.success, onTap: () => Navigator.pop(d, true)),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await CustomerRepo.sellPackage(cid, pkg['id'] as int, ref.read(currentUserProvider)!.id);
      bump(ref);
      if (context.mounted) toast(context, 'تم بيع الباقة لـ ${customer?['name'] ?? ''} وتسجيل ${egp(toD(pkg['price']))} في الخزنة');
    } catch (e) {
      if (context.mounted) toast(context, e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  /// حذف باقة بتأكيد يشرح النتيجة قبل التنفيذ (v1.3.7): بلا اشتراكات
  /// حذف نهائي، اشتراكات نشطة رفض بعددها، منتهية فقط إيقاف عن البيع
  /// حفاظًا على سجل العملاء. النتيجة أو سبب الرفض يظهر في toast.
  Future<void> _deletePackage(BuildContext context, Map<String, Object?> pkg) async {
    final ok = await confirmDialog(
      context,
      'حذف باقة «${pkg['name']}»؟',
      'لو لم تُبع الباقة أبدًا ستُحذف نهائيًا ولا يمكن التراجع. '
      'لو عليها اشتراكات نشطة متبقية سيُرفض الحذف ويظهر عددها. '
      'ولو اشتراكاتها كلها منتهية ستُوقَف عن البيع وتبقى ظاهرة باهتة هنا '
      'حفاظًا على سجل العملاء، ويمكن إعادة تفعيلها من زر التفعيل. '
      'يُسجَّل الحذف في سجل التدقيق.',
      ok: 'حذف الباقة',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    try {
      final r = await CustomerRepo.deletePackage(pkg['id'] as int);
      bump(ref);
      if (context.mounted) {
        toast(context, r.message, error: r.outcome == PackageDeleteOutcome.blocked);
      }
    } catch (e) {
      if (context.mounted) toast(context, e.toString().replaceFirst('Exception: ', ''), error: true);
    }
  }

  Future<void> _topUp(BuildContext context) async {
    final cid = await _pickCustomer(context, 'شحن رصيد');
    if (cid == null || !context.mounted) return;
    final amount = TextEditingController();
    final promo = TextEditingController();
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: 'شحن رصيد',
        width: 440,
        child: Column(children: [
          PHField(controller: amount, label: 'المبلغ المدفوع نقدًا (ج.م)', number: true, autofocus: true),
          const SizedBox(height: 12),
          PHField(controller: promo, label: 'رصيد إضافي ترويجي (اختياري)', number: true),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('شحن', icon: Icons.check_rounded, kind: BtnKind.success, onTap: () async {
            try {
              await CustomerRepo.topUp(cid, double.tryParse(amount.text) ?? 0, ref.read(currentUserProvider)!.id, promo: double.tryParse(promo.text) ?? 0);
              bump(ref);
              if (d.mounted) Navigator.pop(d);
            } catch (e) {
              set(() => err = e.toString().replaceFirst('Exception: ', ''));
            }
          }),
        ],
      )),
    );
    Future.delayed(const Duration(milliseconds: 400), () { amount.dispose(); promo.dispose(); });
  }

  Future<void> _newPackage(BuildContext context) async {
    final name = TextEditingController();
    final price = TextEditingController();
    final hours = TextEditingController();
    final credit = TextEditingController();
    final days = TextEditingController();
    final rules = TextEditingController();
    var kind = 'hours';
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: 'باقة جديدة',
        width: 560,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHField(controller: name, label: 'اسم الباقة', autofocus: true),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in ['hours', 'cash', 'vip', 'limited', 'gift', 'prepaid', 'promo']) ChoiceChipX(pkgKindLabel(k), selected: kind == k, onTap: () => set(() => kind = k)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: PHField(controller: price, label: 'السعر (ج.م)', number: true)),
            const SizedBox(width: 12),
            Expanded(child: PHField(controller: hours, label: 'عدد الساعات', number: true)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: PHField(controller: credit, label: 'قيمة الرصيد (ج.م)', number: true)),
            const SizedBox(width: 12),
            Expanded(child: PHField(controller: days, label: 'الصلاحية (أيام)', number: true)),
          ]),
          const SizedBox(height: 12),
          PHField(controller: rules, label: 'قواعد الاستخدام'),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
            final pr = double.tryParse(price.text);
            if (name.text.trim().isEmpty || pr == null) return set(() => err = 'اكتب الاسم والسعر');
            final h = double.tryParse(hours.text) ?? 0, cr = double.tryParse(credit.text) ?? 0;
            if (h <= 0 && cr <= 0) return set(() => err = 'حدد عدد ساعات أو قيمة رصيد');
            await CustomerRepo.createPackage(name: name.text.trim(), kind: kind, price: pr, hours: h, credit: cr, validDays: int.tryParse(days.text), rules: rules.text.trim().isEmpty ? null : rules.text.trim());
            bump(ref);
            if (d.mounted) Navigator.pop(d);
          }),
        ],
      )),
    );
    Future.delayed(const Duration(milliseconds: 400), () {
      for (final x in [name, price, hours, credit, days, rules]) {
        x.dispose();
      }
    });
  }
}

class _PackageCard extends ConsumerWidget {
  final Map<String, Object?> pkg;
  final bool canManage;
  final VoidCallback onSell;
  final VoidCallback onDelete;
  const _PackageCard({required this.pkg, required this.canManage, required this.onSell, required this.onDelete});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = toI(pkg['active']) == 1;
    return SizedBox(
      width: 320,
      child: Opacity(
        opacity: active ? 1 : .5,
        child: Glass(
          glow: C.violet,
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text('${pkg['name']}', style: T.h3, softWrap: true)),
              const SizedBox(width: SP.sm),
              if (!active) ...[StatusPill('موقوفة', C.red), const SizedBox(width: SP.sm)],
              StatusPill(pkgKindLabel('${pkg['kind']}'), C.violet),
            ]),
            const SizedBox(height: 12),
            Text(egp(toD(pkg['price'])), style: T.num(30, color: C.cyan)),
            const SizedBox(height: 8),
            if (toD(pkg['hours']) > 0) Text('${num2(toD(pkg['hours']))} ساعة لعب', style: T.bodyDim),
            if (toD(pkg['credit']) > 0) Text('رصيد ${egp(toD(pkg['credit']))}', style: T.bodyDim),
            if (pkg['valid_days'] != null) Text('صالحة ${pkg['valid_days']} يوم', style: T.small),
            if (pkg['rules'] != null) Text('${pkg['rules']}', style: T.tiny),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: PHButton('بيع لعميل', icon: Icons.sell_rounded, expand: true, onTap: active ? onSell : null)),
              if (canManage) ...[
                const SizedBox(width: SP.sm),
                IconBtn(active ? Icons.visibility_off_rounded : Icons.visibility_rounded, tooltip: active ? 'إيقاف' : 'تفعيل', onTap: () async {
                  await CustomerRepo.togglePackage(pkg['id'] as int, !active);
                  bump(ref);
                }),
                const SizedBox(width: SP.sm),
                IconBtn(Icons.delete_rounded, tooltip: 'حذف الباقة', color: C.red, onTap: onDelete),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}
