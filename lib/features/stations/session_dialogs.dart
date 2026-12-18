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
import '../../repos/maintenance_repo.dart';
import '../../repos/product_repo.dart';
import '../../repos/session_repo.dart';
import '../../services/export_service.dart';
import '../../services/loyalty.dart';
import '../../services/pricing.dart';
import '../shell/app_shell.dart' show navigate;

String _msg(Object e) => e.toString().replaceFirst('Exception: ', '');

/// شريحة اختيار قابلة للتحديد
class ChoiceChipX extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  const ChoiceChipX(this.label, {super.key, required this.selected, this.onTap, this.icon});
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .4 : 1,
        child: Pressable(
          onTap: onTap,
          pressedScale: .95,
          builder: (_, hover) => AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: selected ? C.brand : null,
              color: selected ? null : Colors.white.withOpacity(hover ? .1 : .06),
              border: Border.all(color: selected ? Colors.transparent : C.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 18, color: selected ? const Color(0xFF021226) : C.text2), const SizedBox(width: 8)],
              Text(label, style: T.btn.copyWith(color: selected ? const Color(0xFF021226) : C.text2)),
            ]),
          ),
        ),
      );
}

// ======================= بدء جلسة =======================
Future<void> showStartSession(BuildContext context, WidgetRef ref, Map<String, Object?> partition) async {
  await showGlassDialog<void>(
    context,
    builder: (_) => _StartDialog(
      partition: partition,
      // v1.3.7: زر «سجّل الدراعات» يقفل النافذة ويفتح الإعدادات على
      // تبويب الأجهزة والدراعات مباشرة (ببوابة باسورد الأدمن المعتادة).
      // السياق والـ ref هنا من الشاشة التي فتحت النافذة، فيبقيان
      // صالحين بعد قفلها.
      onOpenControllerSettings: () {
        ref.read(settingsTabProvider.notifier).state = 'partitions';
        navigate(context, ref, 'settings');
      },
    ),
  );
}

class _StartDialog extends ConsumerStatefulWidget {
  final Map<String, Object?> partition;
  final VoidCallback? onOpenControllerSettings;
  const _StartDialog({required this.partition, this.onOpenControllerSettings});
  @override
  ConsumerState<_StartDialog> createState() => _StartDialogState();
}

class _StartDialogState extends ConsumerState<_StartDialog> {
  String _type = SType.payg;
  int _players = 1;
  int _minutes = 60;
  int? _customerId;
  int? _cpId;
  List<Map<String, Object?>> _cps = [];
  List<Map<String, Object?>> _allCtrls = [];
  List<int?> _slotCtrls = [];
  bool _ctrlsLoaded = false;
  String? _error;
  bool _busy = false;
  final _custom = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadControllers();
  }

  /// أيدي التحكم الافتراضية للوحدة محددة مسبقًا — تركها كما هي يعني المتابعة
  /// بها بضغطة واحدة، وتبديلها اختياري (v1.3.1).
  /// v1.3.6 — الدراع المعطّل في الافتراضية يُستبدل تلقائيًا ببديل سليم
  /// متاح (غير معيّن لوحدة أخرى)، فيفتح لاعب واحد وقته دون تدخل؛ إن لم
  /// يوجد بديل يبقى مكانه والقاعدة في الخادم تسقطه أو ترفض بوضوح.
  Future<void> _loadControllers() async {
    try {
      final all = await MaintenanceRepo.controllers();
      final defaults = await MaintenanceRepo.controllersForPartition(widget.partition['id'] as int);
      if (!mounted) return;
      final slots = [for (final c in defaults.take(2)) c['id'] as int];
      final byId = {for (final c in all) c['id'] as int: c};
      final pid = widget.partition['id'] as int;
      for (var i = 0; i < slots.length; i++) {
        final row = byId[slots[i]];
        if (row != null && row['status'] != 'ok') {
          final spare = all.firstWhere(
            (c) =>
                c['status'] == 'ok' &&
                !slots.contains(c['id'] as int) &&
                (c['partition_id'] == null || c['partition_id'] == pid),
            orElse: () => const <String, Object?>{},
          );
          if (spare.isNotEmpty) slots[i] = spare['id'] as int;
        }
      }
      setState(() {
        _allCtrls = all;
        _slotCtrls = slots;
        _ctrlsLoaded = true;
      });
    } catch (e) {
      // فشل التحميل لا يوقف بدء الجلسة — تُستخدم الافتراضية من الخادم.
      if (!mounted) return;
      setState(() {
        _ctrlsLoaded = true;
        _error = 'تعذر تحميل أيدي التحكم: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  Future<void> _loadPackages() async {
    if (_customerId == null) {
      setState(() {
        _cps = [];
        _cpId = null;
      });
      return;
    }
    final l = await CustomerRepo.activePackagesOf(_customerId!);
    if (!mounted) return;
    setState(() {
      _cps = l;
      _cpId = l.isEmpty ? null : l.first['id'] as int;
    });
  }

  Future<void> _addCustomer() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    String? err;
    final id = await showGlassDialog<int>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: 'عميل جديد',
        width: 420,
        child: Column(children: [
          PHField(controller: name, label: 'اسم العميل', icon: Icons.person_rounded, autofocus: true),
          const SizedBox(height: 12),
          PHField(controller: phone, label: 'رقم الموبايل', icon: Icons.phone_rounded),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('حفظ واختيار', icon: Icons.check_rounded, onTap: () async {
            if (name.text.trim().isEmpty) return set(() => err = 'اكتب اسم العميل');
            try {
              final nid = await CustomerRepo.create(name.text, phone.text.trim().isEmpty ? null : phone.text.trim());
              if (d.mounted) Navigator.pop(d, nid);
            } catch (e) {
              set(() => err = _msg(e));
            }
          }),
        ],
      )),
    );
    name.dispose();
    phone.dispose();
    if (id != null) {
      bump(ref);
      setState(() => _customerId = id);
      await _loadPackages();
    }
  }

  Future<void> _start() async {
    final user = ref.read(currentUserProvider)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var mins = _minutes;
      if (_type == SType.fixed && _custom.text.trim().isNotEmpty) mins = int.tryParse(_custom.text.trim()) ?? _minutes;
      await SessionRepo.start(
        partitionId: widget.partition['id'] as int,
        type: _type,
        userId: user.id,
        players: _players,
        plannedMinutes: _type == SType.fixed ? mins : null,
        customerId: _customerId,
        customerPackageId: _type == SType.package ? _cpId : null,
        controllerIds: _slotCtrls.whereType<int>().toList(),
      );
      bump(ref);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() {
        _busy = false;
        _error = _msg(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.partition;
    final customers = ref.watch(customersProvider).valueOrNull ?? const [];
    final isMulti = Pricing.isMultiPlayers(_players);
    final hourly = SessionRepo.hourlyFor(p, _players);
    final perPlayer = _players > 0 ? hourly / _players : hourly;
    return DialogShell(
      title: 'بدء جلسة — ${p['name']}',
      subtitle: '${p['device_type']}${p['device_model'] != null ? ' · ${p['device_model']}' : ''}',
      width: 560,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('نوع الجلسة', style: T.label),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in [SType.payg, SType.fixed, SType.open, SType.package, SType.vip, SType.multi])
            ChoiceChipX(SType.label(t), selected: _type == t, onTap: () {
              setState(() {
                _type = t;
                if (t == SType.multi && _players < 3) _players = 3;
              });
            }),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: Text('عدد اللاعبين', style: T.label)),
          IconBtn(Icons.remove_rounded, onTap: _players > (_type == SType.multi ? 3 : 1) ? () => setState(() => _players--) : null),
          SizedBox(width: 56, child: Text('$_players', style: T.num(24), textAlign: TextAlign.center)),
          IconBtn(Icons.add_rounded, onTap: _players < Pricing.maxPlayers ? () => setState(() => _players++) : null),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          StatusPill(isMulti ? kLabelMulti : kLabelSingle, isMulti ? C.primarySoft : C.primary),
          const SizedBox(width: 8),
          Text(isMulti ? '3–4 لاعبين بسعر اللعب الجماعي' : '1–2 لاعب بالسعر الفردي', style: T.small),
        ]),
        if (_type == SType.fixed) ...[
          const SizedBox(height: 16),
          Text('المدة', style: T.label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in [30, 60, 90, 120, 180])
              ChoiceChipX(fmtMinutes(m), selected: _custom.text.isEmpty && _minutes == m, onTap: () => setState(() {
                    _minutes = m;
                    _custom.clear();
                  })),
          ]),
          const SizedBox(height: 8),
          PHField(controller: _custom, label: 'أو مدة مخصصة بالدقائق', number: true, onChanged: (_) => setState(() {})),
        ],
        const SizedBox(height: 16),
        PHDropdown<int?>(
          label: _type == SType.package ? 'العميل (مطلوب للباقة)' : 'العميل (اختياري)',
          value: _customerId,
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('بدون عميل')),
            for (final c in customers) DropdownMenuItem<int?>(value: c['id'] as int, child: Text('${c['name']}')),
          ],
          onChanged: (v) {
            _customerId = v;
            _loadPackages();
          },
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PHButton('عميل جديد', icon: Icons.person_add_rounded, kind: BtnKind.soft, onTap: _addCustomer),
        ),
        if (_type == SType.package) ...[
          const SizedBox(height: 12),
          if (_customerId != null && _cps.isEmpty)
            Text('لا توجد باقة ساعات سارية لهذا العميل', style: T.small.copyWith(color: C.amber))
          else if (_cps.isNotEmpty)
            PHDropdown<int?>(
              label: 'الباقة',
              value: _cpId,
              items: [
                for (final cp in _cps)
                  DropdownMenuItem<int?>(value: cp['id'] as int, child: Text('${cp['package_name']} — متبقي ${fmtMinutes(toI(cp['remaining_minutes']))}')),
              ],
              onChanged: (v) => setState(() => _cpId = v),
            ),
        ],
        const SizedBox(height: 16),
        Text('أيدي التحكم', style: T.label),
        const SizedBox(height: 8),
        Text('الافتراضية محددة مسبقًا — اتركها كما هي للمتابعة، أو بدّلها عند الحاجة.', style: T.small),
        const SizedBox(height: 8),
        if (!_ctrlsLoaded)
          const Center(child: CircularProgressIndicator())
        else if (_slotCtrls.isEmpty || !_allCtrls.any((k) => k['status'] == 'ok')) ...[
          // v1.3.7: بلا دراع سليم معيّن سيرفض بدء الجلسة — قلها صراحة
          // وادّ زرًا يوصل لإعداد الدراعات بدل رسالة بلا مخرج.
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.warning_amber_rounded, color: C.amber, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _allCtrls.isEmpty
                    ? 'مفيش دراعات مسجلة لسه — سجّل الدراعات عشان تقدر تبدأ جلسات.'
                    : _slotCtrls.isEmpty
                        ? 'الدراعات مسجلة بس مش معيّنة للوحدة دي — عيّنها من الإعدادات عشان تقدر تبدأ جلسة.'
                        : 'مفيش دراع سليم متاح دلوقتي — راجع حالة الدراعات من الإعدادات.',
                style: T.small.copyWith(color: C.amber),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: PHButton(
              'سجّل الدراعات من الإعدادات',
              icon: Icons.sports_esports_rounded,
              kind: BtnKind.soft,
              onTap: widget.onOpenControllerSettings == null
                  ? null
                  : () {
                      Navigator.pop(context);
                      widget.onOpenControllerSettings!();
                    },
            ),
          ),
        ]
        else
          for (var i = 0; i < _slotCtrls.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            PHDropdown<int?>(
              label: i == 0 ? 'يد التحكم الأولى' : 'يد التحكم الثانية',
              value: _slotCtrls[i],
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('بدون')),
                for (final k in _allCtrls)
                  if (_slotCtrls.length <= 1 || _slotCtrls[1 - i] != k['id'])
                    DropdownMenuItem<int?>(
                      value: k['id'] as int,
                      enabled: k['status'] == 'ok',
                      child: Text(
                          '${MaintenanceRepo.controllerLabel(k['code'])} — ${k['partition_name'] as String? ?? 'احتياطي'}${k['status'] == 'ok' ? '' : ' — تحتاج صيانة'}'),
                    ),
              ],
              onChanged: (v) => setState(() => _slotCtrls[i] = v),
            ),
          ],
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: C.cyan.withOpacity(.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: C.cyan.withOpacity(.25)),
          ),
          child: Row(children: [
            const Icon(Icons.payments_rounded, color: C.cyan),
            const SizedBox(width: 12),
            Expanded(child: Text(_type == SType.package ? 'تُخصم الدقائق من الباقة' : (isMulti ? 'سعر ساعة اللعب الجماعي' : 'سعر الساعة المطبّق'), style: T.bodyDim)),
            if (_type != SType.package)
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${egp(hourly)} / ساعة', style: T.num(18, color: C.cyan)),
                Text('للاعب: ${egp(perPlayer)} / ساعة', style: T.small.copyWith(color: C.text2)),
              ]),
          ]),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(children: [
              const Icon(Icons.error_outline_rounded, color: C.red, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(_error!, style: T.small.copyWith(color: C.red))),
            ]),
          ),
      ]),
      actions: [
        PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(context)),
        PHButton('ابدأ الجلسة', icon: Icons.play_arrow_rounded, kind: BtnKind.success, onTap: _busy ? null : _start),
      ],
    );
  }
}

// ======================= تمديد =======================
Future<void> showExtend(BuildContext context, WidgetRef ref, int sessionId) async {
  await showGlassDialog<void>(
    context,
    builder: (c) => DialogShell(
      title: 'تمديد الجلسة',
      width: 420,
      child: Wrap(spacing: 10, runSpacing: 10, children: [
        for (final m in [15, 30, 60, 90])
          ChoiceChipX('+ ${fmtMinutes(m)}', selected: false, onTap: () async {
            try {
              await SessionRepo.extend(sessionId, m);
              bump(ref);
              if (c.mounted) Navigator.pop(c);
            } catch (e) {
              if (c.mounted) toast(c, _msg(e), error: true);
            }
          }),
      ]),
      actions: [PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c))],
    ),
  );
}

// ======================= إضافة منتجات =======================
Future<void> showAddItems(BuildContext context, WidgetRef ref, int sessionId) async {
  await showGlassDialog<void>(context, builder: (_) => _ItemsDialog(sessionId: sessionId));
}

class _ItemsDialog extends ConsumerStatefulWidget {
  final int sessionId;
  const _ItemsDialog({required this.sessionId});
  @override
  ConsumerState<_ItemsDialog> createState() => _ItemsDialogState();
}

class _ItemsDialogState extends ConsumerState<_ItemsDialog> {
  String _cat = Cat.cold;
  List<Map<String, Object?>> _items = [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final l = await SessionRepo.items(widget.sessionId);
    if (mounted) setState(() => _items = l);
  }

  Future<void> _add(Map<String, Object?> p) async {
    try {
      await SessionRepo.addItem(widget.sessionId, p['id'] as int, 1, ref.read(currentUserProvider)!.id);
      bump(ref);
      await _reload();
    } catch (e) {
      if (mounted) toast(context, _msg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final products = (ref.watch(productsProvider).valueOrNull ?? const [])
        .where((p) => p['category'] == _cat && p['active'] == 1)
        .toList();
    final total = _items.fold<double>(0, (a, i) => a + toD(i['price']) * toD(i['qty']));
    return DialogShell(
      title: 'إضافة منتجات',
      subtitle: 'الأسعار من قائمة الأدمن — لا يمكن تعديلها هنا',
      width: 820,
      child: SizedBox(
        height: 440,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 6,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Seg<String>(
                  items: [for (final c in Cat.all) (c, Cat.label(c))],
                  value: _cat,
                  onChanged: (v) => setState(() => _cat = v),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: products.isEmpty
                    ? const EmptyState(icon: Icons.local_cafe_rounded, title: 'لا توجد منتجات في هذه الفئة', hint: 'يضيفها الأدمن من الإعدادات')
                    : GridView.builder(
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 170, mainAxisExtent: 96, crossAxisSpacing: 10, mainAxisSpacing: 10),
                        itemCount: products.length,
                        itemBuilder: (_, i) {
                          final p = products[i];
                          final out = toI(p['track_stock']) == 1 && toD(p['stock']) <= 0;
                          return Staggered(
                            index: i,
                            from: const Offset(0, 12),
                            child: Opacity(
                              opacity: out ? .4 : 1,
                              child: Pressable(
                                onTap: out ? null : () => _add(p),
                                builder: (_, hover) => Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    color: Colors.white.withOpacity(hover ? .11 : .06),
                                    border: Border.all(color: hover ? C.cyan.withOpacity(.5) : C.line),
                                  ),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                    Text('${p['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
                                    Text(out ? 'نفد المخزون' : egp(toD(p['sale_price'])), style: T.num(15, color: out ? C.red : C.cyan)),
                                  ]),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ]),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 4,
            child: Glass(
              padding: const EdgeInsets.all(16),
              radius: 20,
              child: Column(children: [
                Row(children: [Expanded(child: Text('بنود الجلسة', style: T.h3)), Text(egp(total), style: T.num(18, color: C.cyan))]),
                const SizedBox(height: 8),
                Expanded(
                  child: _items.isEmpty
                      ? Center(child: Text('لم تُضف منتجات بعد', style: T.small))
                      : ListView(children: [
                          for (final it in _items)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(children: [
                                Expanded(child: Text('${it['name']} × ${num2(toD(it['qty']))}', style: T.body)),
                                Text(egp(toD(it['price']) * toD(it['qty'])), style: T.num(14, w: FontWeight.w600)),
                                IconBtn(Icons.close_rounded, color: C.red, onTap: () async {
                                  await SessionRepo.removeItem(it['id'] as int, ref.read(currentUserProvider)!.id);
                                  bump(ref);
                                  _reload();
                                }),
                              ]),
                            ),
                        ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
      actions: [PHButton('تم', icon: Icons.check_rounded, onTap: () => Navigator.pop(context))],
    );
  }
}

// ======================= إنهاء + دفع =======================
Future<void> endSessionFlow(BuildContext context, WidgetRef ref, Map<String, Object?> s) async {
  final ok = await confirmDialog(context, 'إنهاء الجلسة', 'سيتوقف العدّاد ويُحسب المبلغ ثم تنتقل لتسجيل الدفع.', ok: 'إنهاء وحساب');
  if (!ok) return;
  try {
    await SessionRepo.end(s['id'] as int);
    bump(ref);
    if (context.mounted) await showCheckout(context, ref, s['id'] as int);
  } catch (e) {
    if (context.mounted) toast(context, _msg(e), error: true);
  }
}

Future<void> showCheckout(BuildContext context, WidgetRef ref, int sessionId) async {
  await showGlassDialog<void>(context, builder: (_) => _CheckoutDialog(sessionId: sessionId));
}

class _CheckoutDialog extends ConsumerStatefulWidget {
  final int sessionId;
  const _CheckoutDialog({required this.sessionId});
  @override
  ConsumerState<_CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends ConsumerState<_CheckoutDialog> {
  Map<String, Object?>? _s;
  List<Map<String, Object?>> _items = [];
  double _balance = 0;
  int _points = 0;
  List<Map<String, Object?>> _custPackages = [];
  int? _pkgId;
  int _pointsUsed = 0;
  String _method = 'cash';
  final _discount = TextEditingController();
  final _reason = TextEditingController();
  final _cash = TextEditingController();
  final _pointsC = TextEditingController();
  String? _error;
  int? _invoiceId;
  bool _busy = false;
  // v1.3.3: تحصيل الوقت الإضافي (الافتراضي) أو الإعفاء منه،
  // والمقدَّم والباقي لعرضهما بعد الدفع وفي الطباعة.
  bool _chargeOvertime = true;
  double? _tenderedUsed;
  double _changeDueUsed = 0;
  String? _changeActionUsed;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _discount.dispose();
    _reason.dispose();
    _cash.dispose();
    _pointsC.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = await SessionRepo.byId(widget.sessionId);
    final it = await SessionRepo.items(widget.sessionId);
    var bal = 0.0;
    var pts = 0;
    var pkgs = <Map<String, Object?>>[];
    if (s?['customer_id'] != null) {
      final c = await CustomerRepo.byId(toI(s!['customer_id']));
      bal = toD(c?['balance']);
      pts = toI(c?['loyalty_points']);
      // باقات الساعات النشطة تظهر في طرق الدفع (19 ديسمبر 2026)،
      // إلا جلسة الباقة نفسها فقد خصمت ساعاتها عند الإنهاء.
      if (s['type'] != SType.package) {
        pkgs = await CustomerRepo.activePackagesOf(toI(s['customer_id']));
      }
    }
    if (!mounted) return;
    setState(() {
      _s = s;
      _items = it;
      _balance = bal;
      _points = pts;
      _custPackages = pkgs;
      _pkgId = pkgs.isEmpty ? null : toI(pkgs.first['id']);
    });
  }

  double get _play => toD(_s?['play_amount']);
  // الوقت الإضافي (v1.3.3): المبلغ المحفوظ = أساسي + إضافي؛ الاختيار يحدد
  // ما يُحصَّل فعلًا. الإجمالي يتبع الاختيار لحظيًا.
  int get _overtimeMinutes => toI(_s?['overtime_minutes']);
  double get _overtimeAmount => toD(_s?['overtime_amount']);
  bool get _hasOvertime => _overtimeMinutes > 0 && _overtimeAmount > 0;
  double get _basePlay => _play - _overtimeAmount;
  double get _playCharged => _basePlay + (_chargeOvertime ? _overtimeAmount : 0);
  double get _itemsTotal => _items.fold(0.0, (a, i) => a + toD(i['price']) * toD(i['qty']));
  double get _disc => double.tryParse(_discount.text) ?? 0;
  double get _grossTotal => Pricing.invoiceTotal(_playCharged, _itemsTotal, _disc);
  // تغطية الباقة: دقائقها المتاحة من مدة الجلسة، وقيمتها بسعر الساعة.
  Map<String, Object?>? get _selPkg {
    for (final p in _custPackages) {
      if (toI(p['id']) == _pkgId) return p;
    }
    return null;
  }

  int get _pkgCoveredMinutes {
    final p = _selPkg;
    if (p == null || _method != 'package') return 0;
    final billed = toI(_s?['billed_minutes']);
    final remaining = toI(p['remaining_minutes']);
    return billed < remaining ? billed : remaining;
  }

  double get _pkgCoveredAmount {
    if (_pkgCoveredMinutes <= 0) return 0;
    final v = Pricing.playAmount(_pkgCoveredMinutes,
        toD(_s?['hourly_snapshot']), PricingPolicy(rounding: 'minute'));
    return v > _playCharged ? _playCharged : v;
  }

  double get _total {
    final t = _grossTotal - _pkgCoveredAmount;
    return t < 0 ? 0 : round2(t);
  }
  // المبلغ المقدَّم نقدًا — null لو الحقل فارغ (يعني دفع الإجمالي بالضبط).
  double? get _tendered => _cash.text.trim().isEmpty ? null : double.tryParse(_cash.text);
  double get _changeDue =>
      (_method == 'cash' || _method == 'package') && _tendered != null && _tendered! > _total ? round2(_tendered! - _total) : 0;
  int get _pointsToUse => (int.tryParse(_pointsC.text) ?? 0).clamp(0, _points);
  double get _pointsValue => Loyalty.pointsValue(_pointsToUse);
  double get _cashPart => double.tryParse(_cash.text) ?? 0;

  /// تحذير الدفع الناقص — المدفوع والمطلوب والفرق، مع خيار المتابعة
  /// رغم ذلك أو الرجوع لتعديل المبلغ.
  Future<bool> _warnUnderpayment(double tendered) async {
    final shortfall = _total - tendered;
    return confirmDialog(
      context,
      'المبلغ المدفوع أقل من المبلغ المطلوب',
      'المدفوع: ${egp(tendered)} — المطلوب: ${egp(_total)} — المتبقي: ${egp(shortfall)}.\nالفاتورة ستُسجَّل بالمدفوع فقط، والجلسة تنتهي.',
      ok: 'متابعة رغم ذلك',
    );
  }

  /// حوار الباقي عند الدفع الزائد (v1.3.3): يعرض المبلغ وزرين —
  /// إضافة الباقي إلى محفظة العميل (أخضر) أو تسليمه نقدًا (زجاجي).
  /// كل زر بصياغة مهنية مكتفية بذاتها، بلا شرح تحته.
  Future<String?> _askChangeAction({required double total, required double tendered, required double change, required bool hasCustomer}) {
    return showGlassDialog<String>(
      context,
      builder: (c) => DialogShell(
        title: 'باقي مستحق للعميل',
        width: 480,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            'إجمالي الفاتورة ${egp(total)}، والمبلغ المدفوع نقدًا ${egp(tendered)}، والباقي المستحق للعميل ${egp(change)}.',
            style: T.body,
          ),
          const SizedBox(height: 8),
          Text('اختر كيفية التعامل مع الباقي:', style: T.small),
          if (!hasCustomer) ...[
            const SizedBox(height: 8),
            Text('لا يوجد عميل مسجل على الجلسة، لذلك لا يمكن إضافة الباقي إلى محفظة.',
                style: T.small.copyWith(color: C.amber)),
          ],
          const SizedBox(height: 16),
          PHButton('إضافة الباقي إلى محفظة العميل',
              kind: BtnKind.success, expand: true, onTap: hasCustomer ? () => Navigator.pop(c, 'wallet') : null),
          const SizedBox(height: 8),
          PHButton('تسليم الباقي نقدًا للعميل', kind: BtnKind.soft, expand: true, onTap: () => Navigator.pop(c, 'cash')),
        ]),
      ),
    );
  }

  Future<void> _pay() async {
    final user = ref.read(currentUserProvider)!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_disc > 0 && _reason.text.trim().isEmpty) throw Exception('اكتب سبب الخصم');
      var method = _method;
      var pts = 0;
      String? changeAction;
      double? tendered;
      if (_total == 0 && method != 'package') {
        method = 'free';
      } else if (method == 'points') {
        pts = _pointsToUse;
        if (Loyalty.pointsValue(pts) + 0.001 < _total) {
          throw Exception('النقاط لا تغطي كامل المبلغ — الباقي ${egp(_total - Loyalty.pointsValue(pts))}، استخدم «مختلط» مع النقاط');
        }
      } else if (method == 'mixed') {
        pts = _pointsToUse;
      } else if (method == 'cash' || method == 'package') {
        // المبلغ المقدَّم نقدًا (v1.3.3): الحقل الفارغ = دفع الإجمالي بالضبط.
        if (_cash.text.trim().isNotEmpty) {
          tendered = _tendered;
          if (tendered == null) throw Exception('المبلغ المدفوع غير صالح');
          if (tendered < _total) {
            final proceed = await _warnUnderpayment(tendered);
            if (!proceed) {
              if (mounted) setState(() => _busy = false);
              return;
            }
          } else if (tendered > _total) {
            final choice = await _askChangeAction(
              total: _total,
              tendered: tendered,
              change: tendered - _total,
              hasCustomer: _s?['customer_id'] != null,
            );
            if (choice == null) {
              if (mounted) setState(() => _busy = false);
              return;
            }
            changeAction = choice;
          }
        }
      }
      final id = await SessionRepo.checkout(
        sessionId: widget.sessionId,
        userId: user.id,
        userRole: user.role,
        method: method,
        discount: _disc,
        discountReason: _reason.text.trim().isEmpty ? null : _reason.text.trim(),
        cashPart: _cashPart,
        pointsUsed: pts,
        chargeOvertime: _chargeOvertime,
        tendered: tendered,
        changeAction: changeAction,
        customerPackageId: method == 'package' ? _pkgId : null,
      );
      bump(ref);
      if (mounted) setState(() {
        _invoiceId = id;
        _pointsUsed = pts;
        _tenderedUsed = tendered;
        _changeDueUsed = tendered != null && tendered > _total ? round2(tendered - _total) : 0;
        _changeActionUsed = changeAction;
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = _msg(e);
      });
    }
  }

  Future<void> _print() async {
    final rows = <List<Object?>>[
      ['وقت اللعب', '${fmtMinutes(toI(_s?['billed_minutes']))}', egp(_playCharged)],
      if (_hasOvertime)
        ['وقت إضافي', '${fmtMinutes(_overtimeMinutes)}${_chargeOvertime ? '' : ' (معفى)'}', egp(_overtimeAmount)],
      for (final i in _items) [i['name'], 'x${num2(toD(i['qty']))}', egp(toD(i['price']) * toD(i['qty']))],
      if (_disc > 0) ['خصم', _reason.text, '- ${egp(_disc)}'],
      ['الإجمالي', '', egp(_total)],
      if (_tenderedUsed != null) ['المقدَّم', '', egp(_tenderedUsed!)],
      if (_changeDueUsed > 0)
        ['الباقي للعميل', _changeActionUsed == 'wallet' ? 'أُضيف إلى المحفظة' : 'سُلِّم نقدًا', egp(_changeDueUsed)],
    ];
    final path = await ExportService.printable('فاتورة #$_invoiceId', ['البند', 'التفاصيل', 'المبلغ'], rows,
        subtitle: '${Settings.get('shop_name')} — ${fmtDateTime(DateTime.now().millisecondsSinceEpoch)}');
    await ExportService.open(path);
  }

  @override
  Widget build(BuildContext context) {
    if (_s == null) {
      return const DialogShell(title: 'الدفع', width: 400, child: SizedBox(height: 120, child: Center(child: CircularProgressIndicator())));
    }
    final user = ref.watch(currentUserProvider)!;
    final hasCustomer = _s!['customer_id'] != null;

    if (_invoiceId != null) {
      return DialogShell(
        title: 'تم الدفع',
        width: 460,
        child: Column(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 700),
            curve: Curves.elasticOut,
            builder: (_, v, __) => Transform.scale(
              scale: v,
              child: Container(
                width: 92,
                height: 92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: C.green.withOpacity(.16),
                  border: Border.all(color: C.green.withOpacity(.5)),
                  boxShadow: [BoxShadow(color: C.green.withOpacity(.4), blurRadius: 40, spreadRadius: -6)],
                ),
                child: const Icon(Icons.check_rounded, color: C.green, size: 52),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('فاتورة #$_invoiceId', style: T.h3),
          const SizedBox(height: 4),
          Text(egp(_total), style: T.num(34, color: C.green)),
          const SizedBox(height: 8),
          Text('الجهاز أصبح متاحًا لجلسة جديدة', style: T.small),
          if (_pointsUsed > 0) ...[
            const SizedBox(height: 8),
            Text('منها بالنقاط: $_pointsUsed نقطة (= ${egp(Loyalty.pointsValue(_pointsUsed))})', style: T.small.copyWith(color: C.amber)),
          ],
          if (_hasOvertime && !_chargeOvertime) ...[
            const SizedBox(height: 8),
            Text('الوقت الإضافي (${fmtMinutes(_overtimeMinutes)}) — معفى', style: T.small.copyWith(color: C.amber)),
          ],
          if (_changeDueUsed > 0) ...[
            const SizedBox(height: 8),
            Text(
              _changeActionUsed == 'wallet'
                  ? 'الباقي ${egp(_changeDueUsed)} أُضيف إلى محفظة العميل'
                  : 'الباقي ${egp(_changeDueUsed)} سُلِّم نقدًا للعميل',
              style: T.small.copyWith(color: C.green),
            ),
          ],
          if (_tenderedUsed != null && _tenderedUsed! < _total) ...[
            const SizedBox(height: 8),
            Text('المقدَّم ${egp(_tenderedUsed!)} — المتبقي ${egp(_total - _tenderedUsed!)}',
                style: T.small.copyWith(color: C.amber)),
          ],
        ]),
        actions: [
          PHButton('طباعة', icon: Icons.print_rounded, kind: BtnKind.soft, onTap: _print),
          PHButton('إغلاق', icon: Icons.check_rounded, onTap: () => Navigator.pop(context)),
        ],
      );
    }

    return DialogShell(
      title: 'الدفع وإصدار الفاتورة',
      subtitle: '${_s!['partition_name']}${_s!['customer_name'] != null ? ' · ${_s!['customer_name']}' : ''}',
      width: 540,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_hasOvertime) ...[
          KV('وقت اللعب الأساسي (${fmtMinutes(toI(_s!['planned_minutes']))})',
              Text(egp(_basePlay), style: T.num(16, w: FontWeight.w600))),
          KV(
              'وقت إضافي (${fmtMinutes(_overtimeMinutes)} = ${Pricing.overtimeBlocks(_overtimeMinutes)} × ${egp(Pricing.overtimeBlockPiasters(toD(_s!['hourly_snapshot'])) / 100)})',
              Text(egp(_overtimeAmount), style: T.num(16, w: FontWeight.w600))),
          const SizedBox(height: 8),
          Row(children: [
            Checkbox(
              value: _chargeOvertime,
              activeColor: C.electric,
              onChanged: (v) => setState(() => _chargeOvertime = v ?? true),
            ),
            const SizedBox(width: 4),
            Expanded(child: Text('تحصيل الوقت الإضافي', style: T.body)),
          ]),
          Text('إلغاء التحديد يعفي العميل من الوقت الإضافي — يُسجَّل الإعفاء في الفاتورة وسجل التدقيق.',
              style: T.tiny),
        ] else
          KV('وقت اللعب (${fmtMinutes(toI(_s!['billed_minutes']))})', Text(egp(_play), style: T.num(16, w: FontWeight.w700))),
        for (final i in _items)
          KV('${i['name']} × ${num2(toD(i['qty']))}', Text(egp(toD(i['price']) * toD(i['qty'])), style: T.num(16, w: FontWeight.w600))),
        if (Perm.discount(user.role)) ...[
          const Divider(color: C.line, height: 28),
          Row(children: [
            Expanded(child: PHField(controller: _discount, label: 'خصم (ج.م)', number: true, onChanged: (_) => setState(() {}))),
            const SizedBox(width: 8),
            Expanded(flex: 2, child: PHField(controller: _reason, label: 'سبب الخصم')),
          ]),
        ],
        const Divider(color: C.line, height: 28),
        Row(children: [
          Expanded(child: Text('الإجمالي', style: T.h3)),
          CountUp(value: _total, style: T.num(36, color: C.cyan), format: (v) => egp(v), duration: const Duration(milliseconds: 500)),
        ]),
        const SizedBox(height: 16),
        if (_grossTotal > 0) ...[
          Text('طريقة الدفع', style: T.label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChipX('نقدي', icon: Icons.payments_rounded, selected: _method == 'cash', onTap: () => setState(() => _method = 'cash')),
            ChoiceChipX('إلكتروني', icon: Icons.credit_card_rounded, selected: _method == 'electronic', onTap: () => setState(() => _method = 'electronic')),
            ChoiceChipX('مختلط', icon: Icons.call_split_rounded, selected: _method == 'mixed', onTap: () => setState(() => _method = 'mixed')),
            if (_custPackages.isNotEmpty)
              ChoiceChipX('من الباقة + نقدي', icon: Icons.card_giftcard_rounded, selected: _method == 'package', onTap: () => setState(() => _method = 'package')),
            if (hasCustomer)
              ChoiceChipX('من الرصيد (${egp(_balance)})', icon: Icons.account_balance_wallet_rounded, selected: _method == 'balance', onTap: () => setState(() => _method = 'balance')),
            if (hasCustomer && Loyalty.enabled && _points > 0)
              ChoiceChipX('من النقاط', icon: Icons.workspace_premium_rounded, selected: _method == 'points', onTap: () => setState(() {
                    _method = 'points';
                    _pointsC.text = '${Loyalty.pointsNeeded(_total).clamp(0, _points)}';
                  })),
          ]),
          if (_method == 'cash' || _method == 'package') ...[
            const SizedBox(height: 12),
            PHField(controller: _cash, label: 'المبلغ المدفوع نقدًا (ج.م)', number: true, onChanged: (_) => setState(() {})),
            if (_tendered != null) ...[
              const SizedBox(height: 8),
              if (_tendered! > _total)
                Text('الباقي للعميل: ${egp(_changeDue)} — ستختار عند التأكيد: إضافته إلى محفظة العميل أو تسليمه نقدًا.',
                    style: T.small.copyWith(color: C.green))
              else if (_tendered! < _total)
                Text('المبلغ أقل من المطلوب بمقدار ${egp(_total - _tendered!)} — سيظهر تحذير عند التأكيد.',
                    style: T.small.copyWith(color: C.amber)),
            ],
          ],
          if (_method == 'package' && _selPkg != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: C.cyan.withOpacity(.07),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: C.cyan.withOpacity(.3)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (_custPackages.length > 1)
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final p in _custPackages)
                      ChoiceChipX('${p['package_name']} (${fmtMinutes(toI(p['remaining_minutes']))})',
                          selected: _pkgId == toI(p['id']),
                          onTap: () => setState(() => _pkgId = toI(p['id']))),
                  ]),
                Text(
                  'من باقة «${_selPkg!['package_name']}»: ${fmtMinutes(_pkgCoveredMinutes)} من ${fmtMinutes(toI(_s!['billed_minutes']))} '
                  '(= ${egp(_pkgCoveredAmount)}) — المتبقي نقدًا: ${egp(_total)}'
                  '${toI(_selPkg!['remaining_minutes']) - _pkgCoveredMinutes <= 0 ? ' — الباقة هتخلص بعد الدفع' : ' — هيتبقى في الباقة ${fmtMinutes(toI(_selPkg!['remaining_minutes']) - _pkgCoveredMinutes)}'}',
                  style: T.small.copyWith(color: C.text),
                ),
              ]),
            ),
          ],
          if (_method == 'mixed') ...[
            const SizedBox(height: 12),
            PHField(controller: _cash, label: 'المبلغ النقدي (والباقي إلكتروني)', number: true, onChanged: (_) => setState(() {})),
          ],
          if (hasCustomer && Loyalty.enabled && _points > 0 && (_method == 'points' || _method == 'mixed')) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: C.amber.withOpacity(.07),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: C.amber.withOpacity(.3)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.workspace_premium_rounded, color: C.amber, size: 18),
                  const SizedBox(width: 8),
                  Expanded(child: Text('نقاط العميل: $_points نقطة (= ${egp(Loyalty.pointsValue(_points))}) — ${Loyalty.ruleText}', style: T.small)),
                ]),
                const SizedBox(height: 12),
                PHField(controller: _pointsC, label: 'النقاط المستخدمة', number: true, onChanged: (_) => setState(() {})),
                const SizedBox(height: 8),
                Text('قيمة النقاط المستخدمة: ${egp(_pointsValue)}${_method == 'mixed' ? ' — الباقي إلكتروني: ${egp(_total - _cashPart - _pointsValue)}' : ''}', style: T.small.copyWith(color: C.text)),
              ]),
            ),
          ],
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(children: [
              const Icon(Icons.error_outline_rounded, color: C.red, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(_error!, style: T.small.copyWith(color: C.red))),
            ]),
          ),
      ]),
      actions: [
        PHButton('لاحقًا', kind: BtnKind.ghost, onTap: () => Navigator.pop(context)),
        PHButton('تأكيد الدفع', icon: Icons.check_circle_rounded, kind: BtnKind.success, onTap: _busy ? null : _pay),
      ],
    );
  }
}

/// حالة الوحدة الديناميكية (لون + أيقونة + نص)
class PartitionState {
  final String key; // available | running | paused | awaiting | maintenance | disabled
  final String label;
  final Color color;
  final IconData icon;
  const PartitionState(this.key, this.label, this.color, this.icon);

  static PartitionState of(Map<String, Object?> p, Map<String, Object?>? session) {
    if (session != null) {
      switch (session['status']) {
        case 'paused':
          return const PartitionState('paused', 'متوقف مؤقتًا', C.amber, Icons.pause_circle_rounded);
        case 'ended':
          return const PartitionState('awaiting', 'بانتظار الدفع', C.violet, Icons.receipt_long_rounded);
        default:
          return const PartitionState('running', 'يعمل', C.cyan, Icons.play_circle_rounded);
      }
    }
    switch (p['status']) {
      case 'maintenance':
        return const PartitionState('maintenance', 'صيانة', C.red, Icons.build_circle_rounded);
      case 'disabled':
        return const PartitionState('disabled', 'معطّل', C.text3, Icons.block_rounded);
      default:
        return const PartitionState('available', 'متاح', C.green, Icons.check_circle_rounded);
    }
  }
}

