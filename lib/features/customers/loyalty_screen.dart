import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/customer_repo.dart';
import 'customers_screen.dart' show tierColor;

/// الولاء والمكافآت (القسم 9) — القواعد تُعدَّل من الأدمن فقط في الإعدادات
class LoyaltyScreen extends ConsumerWidget {
  const LoyaltyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(revisionProvider);
    final user = ref.watch(currentUserProvider)!;
    return ScreenPad(
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageHeader('الولاء والمكافآت', subtitle: 'نقاط مقابل ساعات اللعب والمشتريات، تُستبدل برصيد في حساب العميل', actions: [
            if (Perm.isManager(user.role)) PHButton('مكافأة جديدة', icon: Icons.add_rounded, onTap: () => _newReward(context, ref)),
          ]),
          Wrap(spacing: 18, runSpacing: 18, children: [
            _tier(0, 'برونزي', 0, 0),
            _tier(1, 'فضي', 1, Settings.getI('tier_silver')),
            _tier(2, 'ذهبي', 2, Settings.getI('tier_gold')),
            _tier(3, 'VIP', 3, Settings.getI('tier_vip')),
          ]),
          const SizedBox(height: 10),
          Text('القاعدة الحالية: ${Settings.get('loyalty_pts_per_hour')} نقطة لكل ساعة + ${Settings.get('loyalty_pts_per_10egp')} نقطة لكل 10 ج.م', style: T.small),
          const SizedBox(height: 26),
          Text('المكافآت', style: T.h3),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, Object?>>>(
            future: CustomerRepo.rewards(),
            builder: (c, s) {
              if (!s.hasData) return const SizedBox();
              if (s.data!.isEmpty) return Text('لا توجد مكافآت بعد', style: T.small);
              return PHTable(
                flex: const [2, 1.2, 1.2, 1.6],
                headers: const ['المكافأة', 'النقاط', 'القيمة', ''],
                rows: [
                  for (final r in s.data!)
                    [
                      Text('${r['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                      Text('${r['points_cost']}', style: T.num(15, color: C.amber)),
                      Text(egp(toD(r['credit_value'])), style: T.num(15, color: C.cyan)),
                      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                        PHButton('استبدال', icon: Icons.redeem_rounded, kind: BtnKind.soft, onTap: toI(r['active']) == 1 ? () => _redeem(context, ref, r) : null),
                        if (Perm.isManager(user.role)) ...[
                          const SizedBox(width: 6),
                          IconBtn(toI(r['active']) == 1 ? Icons.visibility_off_rounded : Icons.visibility_rounded, onTap: () async {
                            await CustomerRepo.toggleReward(r['id'] as int, toI(r['active']) != 1);
                            bump(ref);
                          }),
                        ],
                      ]),
                    ],
                ],
              );
            },
          ),
          const SizedBox(height: 26),
          Text('لوحة المتصدرين', style: T.h3),
          const SizedBox(height: 12),
          FutureBuilder<List<Map<String, Object?>>>(
            future: CustomerRepo.all(),
            builder: (c, s) {
              if (!s.hasData) return const SizedBox();
              final list = [...s.data!]..sort((a, b) => toI(b['loyalty_points']).compareTo(toI(a['loyalty_points'])));
              return PHTable(
                flex: const [.6, 2, 1.2, 1.2],
                headers: const ['#', 'العميل', 'المستوى', 'النقاط'],
                rows: [
                  for (int i = 0; i < list.length && i < 10; i++)
                    [
                      Text('${i + 1}', style: T.num(15, color: i == 0 ? C.amber : C.text2)),
                      Text('${list[i]['name']}', style: T.body),
                      Builder(builder: (_) {
                        final t = CustomerRepo.tierOf(toI(list[i]['loyalty_points']));
                        return StatusPill(t.name, tierColor(t.level));
                      }),
                      Text(num0(toI(list[i]['loyalty_points'])), style: T.num(15, w: FontWeight.w700)),
                    ],
                ],
              );
            },
          ),
        ]),
      ),
    );
  }

  Widget _tier(int i, String name, int level, int pts) => Staggered(
        index: i,
        child: SizedBox(
          width: 230,
          child: StatTile(label: name, icon: Icons.workspace_premium_rounded, color: tierColor(level), value: Text(level == 0 ? 'البداية' : '${num0(pts)} نقطة', style: T.num(24)), foot: level == 0 ? 'كل عميل جديد' : 'يبدأ عند هذا الرصيد'),
        ),
      );

  Future<void> _redeem(BuildContext context, WidgetRef ref, Map<String, Object?> reward) async {
    final customers = await CustomerRepo.all();
    if (!context.mounted) return;
    int? sel;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: 'استبدال «${reward['name']}»',
        subtitle: 'تُخصم ${reward['points_cost']} نقطة وتُضاف ${egp(toD(reward['credit_value']))} لرصيد العميل',
        width: 460,
        child: PHDropdown<int?>(
          label: 'العميل',
          value: sel,
          items: [for (final c in customers) DropdownMenuItem<int?>(value: c['id'] as int, child: Text('${c['name']} — ${c['loyalty_points']} نقطة'))],
          onChanged: (v) => set(() => sel = v),
        ),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('استبدال', icon: Icons.redeem_rounded, kind: BtnKind.success, onTap: sel == null ? null : () async {
            try {
              await CustomerRepo.redeem(sel!, reward['id'] as int, ref.read(currentUserProvider)!.id);
              bump(ref);
              if (d.mounted) Navigator.pop(d);
              if (context.mounted) toast(context, 'تم الاستبدال');
            } catch (e) {
              if (d.mounted) toast(d, e.toString().replaceFirst('Exception: ', ''), error: true);
            }
          }),
        ],
      )),
    );
  }

  Future<void> _newReward(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final pts = TextEditingController();
    final val = TextEditingController();
    await showGlassDialog<void>(
      context,
      builder: (d) => DialogShell(
        title: 'مكافأة جديدة',
        width: 440,
        child: Column(children: [
          PHField(controller: name, label: 'اسم المكافأة (مثال: ساعة مجانية)', autofocus: true),
          const SizedBox(height: 12),
          PHField(controller: pts, label: 'النقاط المطلوبة', number: true),
          const SizedBox(height: 12),
          PHField(controller: val, label: 'قيمتها كرصيد (ج.م)', number: true),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
            final p = int.tryParse(pts.text), v = double.tryParse(val.text);
            if (name.text.trim().isEmpty || p == null || v == null) return;
            await CustomerRepo.createReward(name.text.trim(), p, v);
            bump(ref);
            if (d.mounted) Navigator.pop(d);
          }),
        ],
      ),
    );
    name.dispose();
    pts.dispose();
    val.dispose();
  }
}
