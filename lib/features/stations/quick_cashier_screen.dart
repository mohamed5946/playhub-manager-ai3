import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/product_repo.dart';
import '../../repos/session_repo.dart';
import 'live.dart';
import 'session_dialogs.dart';

/// وضع الكاشير السريع: أزرار كبيرة لأهم العمليات (القسم 11.5)
class QuickCashierScreen extends ConsumerWidget {
  const QuickCashierScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = ref.watch(partitionsProvider).valueOrNull ?? const [];
    final sessions = ref.watch(openSessionsProvider).valueOrNull ?? const [];
    final byPart = {for (final s in sessions) toI(s['partition_id']): s};
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('كاشير سريع', subtitle: 'اختر الغرفة ثم نفّذ بضغطة واحدة', actions: [
          PHButton('بيع منتجات مباشر', icon: Icons.shopping_bag_rounded, kind: BtnKind.soft, onTap: () => _directSale(context, ref)),
        ]),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.only(bottom: 20),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 420, mainAxisExtent: 210, crossAxisSpacing: 18, mainAxisSpacing: 18),
            itemCount: parts.length,
            itemBuilder: (_, i) {
              final p = parts[i];
              final s = byPart[p['id'] as int];
              final st = PartitionState.of(p, s);
              return Staggered(index: i, child: _QuickCard(partition: p, session: s, st: st));
            },
          ),
        ),
      ]),
    );
  }

  Future<void> _directSale(BuildContext context, WidgetRef ref) async {
    await showGlassDialog<void>(context, builder: (_) => const _DirectSaleDialog());
  }
}

class _QuickCard extends ConsumerWidget {
  final Map<String, Object?> partition;
  final Map<String, Object?>? session;
  final PartitionState st;
  const _QuickCard({required this.partition, required this.session, required this.st});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session;
    return Glass(
      glow: st.key == 'available' ? null : st.color,
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${partition['name']}', style: T.h2)),
          StatusPill(st.label, st.color, icon: st.icon),
        ]),
        const SizedBox(height: 10),
        if (s != null)
          Row(children: [
            LiveTimer(session: s, size: 30, countdown: s['type'] == SType.fixed),
            const Spacer(),
            LiveAmount(session: s, size: 20),
          ])
        else
          const SizedBox(height: 30),
        const Spacer(),
        _buttons(context, ref),
      ]),
    );
  }

  Widget _buttons(BuildContext context, WidgetRef ref) {
    final s = session;
    switch (st.key) {
      case 'available':
        return PHButton('بدء جلسة', icon: Icons.play_arrow_rounded, kind: BtnKind.success, big: true, expand: true, onTap: () => showStartSession(context, ref, partition));
      case 'running':
      case 'paused':
        return Row(children: [
          Expanded(child: PHButton('منتج', icon: Icons.add_rounded, kind: BtnKind.soft, onTap: () => showAddItems(context, ref, s!['id'] as int))),
          const SizedBox(width: 8),
          if (s!['type'] == SType.fixed) ...[
            Expanded(child: PHButton('تمديد', icon: Icons.more_time_rounded, kind: BtnKind.soft, onTap: () => showExtend(context, ref, s['id'] as int))),
            const SizedBox(width: 8),
          ],
          Expanded(child: PHButton('إنهاء', icon: Icons.stop_rounded, kind: BtnKind.danger, onTap: () => endSessionFlow(context, ref, s))),
        ]);
      case 'awaiting':
        return PHButton('الدفع', icon: Icons.receipt_long_rounded, big: true, expand: true, onTap: () => showCheckout(context, ref, s!['id'] as int));
      default:
        return Text(st.label, style: T.small);
    }
  }
}

/// بيع مباشر لعميل عابر دون جلسة
class _DirectSaleDialog extends ConsumerStatefulWidget {
  const _DirectSaleDialog();
  @override
  ConsumerState<_DirectSaleDialog> createState() => _DirectSaleState();
}

class _DirectSaleState extends ConsumerState<_DirectSaleDialog> {
  String _cat = Cat.cold;
  final Map<int, (Map<String, Object?>, double)> _cart = {};
  String _method = 'cash';
  String? _error;

  double get _total => _cart.values.fold(0.0, (a, e) => a + toD(e.$1['sale_price']) * e.$2);

  Future<void> _pay() async {
    try {
      final user = ref.read(currentUserProvider)!;
      await SessionRepo.sellProducts(
        lines: [for (final e in _cart.values) CartLine(e.$1['id'] as int, '${e.$1['name']}', toD(e.$1['sale_price']), e.$2)],
        userId: user.id,
        method: _method,
      );
      bump(ref);
      if (mounted) {
        Navigator.pop(context);
        toast(context, 'تم البيع وتسجيل الفاتورة');
      }
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = (ref.watch(productsProvider).valueOrNull ?? const []).where((p) => p['category'] == _cat && p['active'] == 1).toList();
    return DialogShell(
      title: 'بيع منتجات مباشر',
      width: 760,
      child: SizedBox(
        height: 420,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 6,
            child: Column(children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Seg<String>(items: [for (final c in Cat.all) (c, Cat.label(c))], value: _cat, onChanged: (v) => setState(() => _cat = v)),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 160, mainAxisExtent: 88, crossAxisSpacing: 10, mainAxisSpacing: 10),
                  itemCount: products.length,
                  itemBuilder: (_, i) {
                    final p = products[i];
                    return Pressable(
                      onTap: () => setState(() {
                        final id = p['id'] as int;
                        _cart[id] = (p, (_cart[id]?.$2 ?? 0.0) + 1);
                      }),
                      builder: (_, hover) => Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          color: Colors.white.withOpacity(hover ? .11 : .06),
                          border: Border.all(color: hover ? C.cyan.withOpacity(.5) : C.line),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text('${p['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
                          Text(egp(toD(p['sale_price'])), style: T.num(14, color: C.cyan)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
          const SizedBox(width: 18),
          Expanded(
            flex: 4,
            child: Glass(
              padding: const EdgeInsets.all(14),
              radius: 20,
              child: Column(children: [
                Expanded(
                  child: _cart.isEmpty
                      ? Center(child: Text('السلة فارغة', style: T.small))
                      : ListView(children: [
                          for (final e in _cart.entries)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(children: [
                                Expanded(child: Text('${e.value.$1['name']} × ${num2(e.value.$2)}', style: T.body)),
                                IconBtn(Icons.close_rounded, color: C.red, onTap: () => setState(() => _cart.remove(e.key))),
                              ]),
                            ),
                        ]),
                ),
                const Divider(color: C.line),
                Row(children: [Expanded(child: Text('الإجمالي', style: T.h3)), Text(egp(_total), style: T.num(20, color: C.cyan))]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: ChoiceChipX('نقدي', selected: _method == 'cash', onTap: () => setState(() => _method = 'cash'))),
                  const SizedBox(width: 8),
                  Expanded(child: ChoiceChipX('إلكتروني', selected: _method == 'electronic', onTap: () => setState(() => _method = 'electronic'))),
                ]),
                if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: T.tiny.copyWith(color: C.red))),
              ]),
            ),
          ),
        ]),
      ),
      actions: [
        PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(context)),
        PHButton('تسجيل البيع', icon: Icons.check_rounded, kind: BtnKind.success, onTap: _cart.isEmpty ? null : _pay),
      ],
    );
  }
}
