import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/product_repo.dart';

/// المنتجات والمخزون (القسم 11.1): المدير يضيف كميات ويسجل التالف — تعريف المنتجات والأسعار من الأدمن في الإعدادات
class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});
  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  String _view = 'stock';

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final user = ref.watch(currentUserProvider)!;
    final products = ref.watch(productsProvider).valueOrNull ?? const [];
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('المنتجات والمخزون', subtitle: 'الأسعار يحددها الأدمن — الموظف يبيع من القائمة فقط', actions: [
          Seg<String>(items: const [('stock', 'المخزون'), ('moves', 'الحركات'), ('sales', 'المبيعات والهامش')], value: _view, onChanged: (v) => setState(() => _view = v)),
        ]),
        Expanded(
          child: SingleChildScrollView(
            child: switch (_view) {
              'moves' => _moves(),
              'sales' => _sales(),
              _ => _stock(products, user.role),
            },
          ),
        ),
      ]),
    );
  }

  Widget _stock(List<Map<String, Object?>> products, String role) {
    final list = products.where((p) => toI(p['active']) == 1).toList();
    return PHTable(
      flex: const [2, 1.4, 1.1, 1.1, 1.1, 1.8],
      headers: const ['المنتج', 'الفئة', 'السعر', 'المخزون', 'حد الطلب', ''],
      rows: [
        for (final p in list)
          [
            Text('${p['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
            Text(Cat.label('${p['category']}'), style: T.small),
            Text(egp(toD(p['sale_price'])), style: T.num(14, color: C.cyan)),
            toI(p['track_stock']) == 1
                ? Text(num2(toD(p['stock'])), style: T.num(15, color: (p['reorder_level'] != null && toD(p['stock']) <= toD(p['reorder_level'])) ? C.red : C.green))
                : Text('غير مُتتبَّع', style: T.tiny),
            Text(p['reorder_level'] == null ? '-' : num2(toD(p['reorder_level'])), style: T.small),
            toI(p['track_stock']) == 1 && Perm.manageInventory(role)
                ? Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    PHButton('إضافة', icon: Icons.add_rounded, kind: BtnKind.soft, onTap: () => _move(p, 'add')),
                    const SizedBox(width: 6),
                    PHButton('تالف', icon: Icons.delete_sweep_rounded, kind: BtnKind.danger, onTap: () => _move(p, 'loss')),
                  ])
                : const SizedBox(),
          ],
      ],
    );
  }

  Widget _moves() => FutureBuilder<List<Map<String, Object?>>>(
        future: ProductRepo.movements(),
        builder: (c, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          const lbl = {'add': 'إضافة', 'sale': 'بيع', 'loss': 'تلف / فقد', 'return': 'مرتجع'};
          return PHTable(
            flex: const [1.6, 2, 1.2, 1, 2],
            headers: const ['الوقت', 'المنتج', 'النوع', 'الكمية', 'السبب'],
            rows: [
              for (final m in s.data!)
                [
                  Text(fmtDateTime(toI(m['ts'])), style: T.tiny.copyWith(color: C.text2)),
                  Text('${m['product_name']}', style: T.body),
                  StatusPill(lbl['${m['kind']}'] ?? '${m['kind']}', (m['kind'] == 'add' || m['kind'] == 'return') ? C.green : (m['kind'] == 'loss' ? C.red : C.cyan)),
                  Text(num2(toD(m['qty'])), style: T.num(14, w: FontWeight.w600)),
                  Text('${m['reason'] ?? ''}', style: T.small),
                ],
            ],
          );
        },
      );

  Widget _sales() {
    final now = DateTime.now();
    return FutureBuilder<List<Map<String, Object?>>>(
      future: ProductRepo.salesReport(startOfDay(now.subtract(const Duration(days: 29))), endOfDay(now)),
      builder: (c, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('آخر 30 يومًا', style: T.small),
          const SizedBox(height: 10),
          PHTable(
            flex: const [2, 1, 1.2, 1.2, 1.2],
            headers: const ['المنتج', 'الكمية', 'الإيراد', 'التكلفة', 'الهامش'],
            rows: [
              for (final r in s.data!)
                [
                  Text('${r['name']}', style: T.body),
                  Text(num2(toD(r['qty'])), style: T.num(14, w: FontWeight.w600)),
                  Text(egp(toD(r['revenue'])), style: T.num(14, color: C.cyan)),
                  Text(egp(toD(r['cost'])), style: T.num(14, w: FontWeight.w600)),
                  Text(egp(toD(r['revenue']) - toD(r['cost'])), style: T.num(14, color: C.green)),
                ],
            ],
          ),
        ]);
      },
    );
  }

  Future<void> _move(Map<String, Object?> p, String kind) async {
    final qty = TextEditingController();
    final reason = TextEditingController();
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: '${kind == 'add' ? 'إضافة مخزون' : 'تسجيل تالف / فقد'} — ${p['name']}',
        width: 440,
        child: Column(children: [
          PHField(controller: qty, label: 'الكمية', number: true, autofocus: true),
          const SizedBox(height: 12),
          PHField(controller: reason, label: kind == 'loss' ? 'السبب (إلزامي)' : 'ملاحظة (مثال: فاتورة مورد)'),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('تسجيل', icon: Icons.check_rounded, onTap: () async {
            final q = double.tryParse(qty.text);
            if (q == null || q <= 0) return set(() => err = 'اكتب كمية صحيحة');
            if (kind == 'loss' && reason.text.trim().isEmpty) return set(() => err = 'اكتب سبب التلف');
            if (kind == 'loss' && q > toD(p['stock'])) return set(() => err = 'الكمية أكبر من المخزون');
            await ProductRepo.moveStock(p['id'] as int, kind, q, reason: reason.text.trim().isEmpty ? null : reason.text.trim(), userId: ref.read(currentUserProvider)!.id);
            bump(ref);
            if (d.mounted) Navigator.pop(d);
          }),
        ],
      )),
    );
    qty.dispose();
    reason.dispose();
  }
}

