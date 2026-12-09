import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/product_repo.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX;

/// تبويب «المنتجات والأسعار» — الأدمن وحده (القسم 6)
class ProductsTab extends ConsumerWidget {
  const ProductsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(productsProvider).valueOrNull ?? const [];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('${products.length} منتج في 4 فئات ثابتة', style: T.bodyDim)),
        PHButton('منتج جديد', icon: Icons.add_rounded, onTap: () => editProduct(context, ref, null)),
      ]),
      const SizedBox(height: 16),
      for (final cat in Cat.all) ...[
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 10),
          child: Text(Cat.label(cat), style: T.h3.copyWith(color: C.cyan)),
        ),
        Builder(builder: (_) {
          final list = products.where((p) => p['category'] == cat).toList();
          if (list.isEmpty) return Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('لا توجد منتجات', style: T.small));
          return PHTable(
            flex: const [2.2, 1.1, 1.1, 1, 1, 1.3],
            headers: const ['المنتج', 'سعر البيع', 'سعر الشراء', 'المخزون', 'الحالة', ''],
            rows: [
              for (final p in list)
                [
                  Text('${p['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  Text(egp(toD(p['sale_price'])), style: T.num(14, color: C.cyan)),
                  Text(p['cost_price'] == null ? '-' : egp(toD(p['cost_price'])), style: T.num(14, w: FontWeight.w600)),
                  Text(toI(p['track_stock']) == 1 ? num2(toD(p['stock'])) : 'غير مفعّل', style: T.small.copyWith(color: C.text)),
                  StatusPill(toI(p['active']) == 1 ? 'متاح' : 'موقوف', toI(p['active']) == 1 ? C.green : C.text3),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    IconBtn(Icons.edit_rounded, tooltip: 'تعديل', onTap: () => editProduct(context, ref, p)),
                    const SizedBox(width: 6),
                    IconBtn(Icons.delete_outline_rounded, tooltip: 'حذف / إيقاف', color: C.red, onTap: () async {
                      final ok = await confirmDialog(context, 'حذف المنتج', 'لو له مبيعات سابقة سيُوقَف بدل الحذف للحفاظ على التقارير.', danger: true, ok: 'متابعة');
                      if (!ok) return;
                      final r = await ProductRepo.deleteOrDeactivate(p['id'] as int);
                      bump(ref);
                      if (context.mounted) toast(context, r == 'deleted' ? 'تم الحذف' : 'تم إيقاف المنتج (له سجل مبيعات)');
                    }),
                  ]),
                ],
            ],
          );
        }),
      ],
    ]);
  }
}

Future<void> editProduct(BuildContext context, WidgetRef ref, Map<String, Object?>? p) async {
  final name = TextEditingController(text: '${p?['name'] ?? ''}');
  final price = TextEditingController(text: p == null ? '' : num2(toD(p['sale_price'])));
  final cost = TextEditingController(text: p?['cost_price'] == null ? '' : num2(toD(p!['cost_price'])));
  final stock = TextEditingController(text: p == null ? '0' : num2(toD(p['stock'])));
  final reorder = TextEditingController(text: p?['reorder_level'] == null ? '' : num2(toD(p!['reorder_level'])));
  final sku = TextEditingController(text: '${p?['sku'] ?? ''}');
  var cat = (p?['category'] as String?) ?? Cat.cold;
  var track = toI(p?['track_stock']) == 1;
  var active = p == null ? true : toI(p['active']) == 1;
  String? err;
  await showGlassDialog<void>(
    context,
    builder: (c) => StatefulBuilder(builder: (c, set) => DialogShell(
      title: p == null ? 'منتج جديد' : 'تعديل منتج',
      width: 560,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PHField(controller: name, label: 'اسم المنتج', autofocus: true),
        const SizedBox(height: 14),
        Text('الفئة', style: T.label),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final k in Cat.all) ChoiceChipX(Cat.label(k), selected: cat == k, onTap: () => set(() => cat = k))]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: PHField(controller: price, label: 'سعر البيع (ج.م)', number: true)),
          const SizedBox(width: 12),
          Expanded(child: PHField(controller: cost, label: 'سعر الشراء (اختياري)', number: true)),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Text('تفعيل تتبّع المخزون', style: T.body)),
          Checkbox(value: track, activeColor: C.electric, onChanged: (v) => set(() => track = v ?? false)),
        ]),
        if (track) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: PHField(controller: stock, label: 'الكمية الحالية', number: true)),
            const SizedBox(width: 12),
            Expanded(child: PHField(controller: reorder, label: 'حد إعادة الطلب', number: true)),
          ]),
        ],
        const SizedBox(height: 14),
        PHField(controller: sku, label: 'SKU / Barcode (اختياري)'),
        if (p != null) ...[
          const SizedBox(height: 10),
          Row(children: [Expanded(child: Text('متاح للبيع', style: T.body)), Checkbox(value: active, activeColor: C.electric, onChanged: (v) => set(() => active = v ?? false))]),
        ],
        if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
      ]),
      actions: [
        PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
        PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
          final pr = double.tryParse(price.text);
          if (name.text.trim().isEmpty) return set(() => err = 'اكتب اسم المنتج');
          if (pr == null || pr < 0) return set(() => err = 'اكتب سعر بيع صحيحًا');
          final cs = cost.text.trim().isEmpty ? null : double.tryParse(cost.text);
          final st = double.tryParse(stock.text) ?? 0;
          final ro = reorder.text.trim().isEmpty ? null : double.tryParse(reorder.text);
          if (p == null) {
            await ProductRepo.create(name: name.text.trim(), category: cat, price: pr, cost: cs, stock: st, trackStock: track, reorder: ro, sku: sku.text.trim().isEmpty ? null : sku.text.trim());
          } else {
            await ProductRepo.update(p['id'] as int, {
              'name': name.text.trim(),
              'category': cat,
              'sale_price': pr,
              'cost_price': cs,
              'track_stock': track ? 1 : 0,
              'reorder_level': ro,
              'sku': sku.text.trim().isEmpty ? null : sku.text.trim(),
              'active': active ? 1 : 0,
            });
          }
          bump(ref);
          if (c.mounted) Navigator.pop(c);
        }),
      ],
    )),
  );
  for (final x in [name, price, cost, stock, reorder, sku]) {
    x.dispose();
  }
}

