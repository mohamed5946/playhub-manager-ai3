import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/maintenance_repo.dart';
import '../../repos/partition_repo.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX, PartitionState;

/// تبويب «الأجهزة / الـ Partitions» (القسم 5.4) — Partition = غرفة + جهاز واحد (1:1)
class PartitionsTab extends ConsumerWidget {
  const PartitionsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(revisionProvider);
    final sessions = ref.watch(openSessionsProvider).valueOrNull ?? const [];
    final byPart = {for (final s in sessions) toI(s['partition_id']): s};
    return FutureBuilder<List<Map<String, Object?>>>(
      future: PartitionRepo.all(includeArchived: true),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        final active = list.where((p) => toI(p['archived']) == 0).length;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('$active Partition = $active ${active == 1 ? 'جهاز' : 'أجهزة'} (علاقة 1:1) — هذا العدد هو مرجع النظام الوحيد لعدد الأجهزة', style: T.bodyDim),
            ),
            PHButton('Partition جديد', icon: Icons.add_rounded, onTap: () => _edit(context, ref, null)),
          ]),
          const SizedBox(height: 16),
          PHTable(
            flex: const [1.6, 1, 1.2, 1.1, 1.2, 1.6],
            headers: const ['الغرفة', 'الجهاز', 'سعر الساعة', 'الصفة', 'الحالة', ''],
            rows: [
              for (final p in list)
                [
                  Text('${p['name']}${toI(p['archived']) == 1 ? '  (مؤرشف)' : ''}', style: T.body.copyWith(fontWeight: FontWeight.w700, color: toI(p['archived']) == 1 ? C.text3 : C.text)),
                  Text('${p['device_type']}${p['device_model'] != null && '${p['device_model']}'.isNotEmpty ? ' ${p['device_model']}' : ''}', style: T.small.copyWith(color: C.text)),
                  Text(p['hourly_price'] == null ? 'الأساسي (${egp(Settings.getD('base_hourly'))})' : egp(toD(p['hourly_price'])), style: T.small.copyWith(color: C.text)),
                  Text(p['room_class'] == 'vip' ? 'VIP' : 'عادية', style: T.small),
                  Builder(builder: (_) {
                    final st = toI(p['archived']) == 1 ? const PartitionState('x', 'مؤرشف', C.text3, Icons.archive_rounded) : PartitionState.of(p, byPart[p['id'] as int]);
                    return StatusPill(st.label, st.color);
                  }),
                  toI(p['archived']) == 1
                      ? const SizedBox()
                      : Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                          IconBtn(Icons.edit_rounded, tooltip: 'تعديل', onTap: () => _edit(context, ref, p)),
                          const SizedBox(width: 6),
                          IconBtn(p['status'] == 'disabled' ? Icons.toggle_off_rounded : Icons.toggle_on_rounded,
                              tooltip: p['status'] == 'disabled' ? 'إعادة تفعيل' : 'تعطيل', color: p['status'] == 'disabled' ? C.text3 : C.green, onTap: () async {
                            try {
                              await PartitionRepo.setDisabled(p['id'] as int, p['status'] != 'disabled');
                              bump(ref);
                            } catch (e) {
                              if (context.mounted) toast(context, e.toString().replaceFirst('Exception: ', ''), error: true);
                            }
                          }),
                          const SizedBox(width: 6),
                          IconBtn(Icons.delete_outline_rounded, tooltip: 'حذف', color: C.red, onTap: () async {
                            final ok = await confirmDialog(context, 'حذف ${p['name']}', 'لو له سجل مالي أو جلسات سابقة سيتحول إلى «مؤرشف» بدل الحذف. الحذف النهائي لوحدة لم تُستخدم فقط.', danger: true, ok: 'متابعة');
                            if (!ok) return;
                            try {
                              final r = await PartitionRepo.deleteOrArchive(p['id'] as int);
                              bump(ref);
                              if (context.mounted) toast(context, r == 'deleted' ? 'تم الحذف النهائي' : 'تمت الأرشفة — يبقى ظاهرًا في التقارير');
                            } catch (e) {
                              if (context.mounted) toast(context, e.toString().replaceFirst('Exception: ', ''), error: true);
                            }
                          }),
                        ]),
                ],
            ],
          ),
          const SizedBox(height: 14),
          Text('التعديل يسري على الجلسات الجديدة فقط. الجلسات والفواتير السابقة تحتفظ ببياناتها وسعرها.', style: T.small),
          const SizedBox(height: 28),
          const _ControllersAssignment(),
        ]);
      },
    );
  }

  Future<void> _edit(BuildContext context, WidgetRef ref, Map<String, Object?>? p) async {
    final nextN = await PartitionRepo.nextNumber();
    final name = TextEditingController(text: p == null ? 'Partition $nextN' : '${p['name']}');
    final model = TextEditingController(text: '${p?['device_model'] ?? ''}');
    final price = TextEditingController(text: p?['hourly_price'] == null ? '' : num2(toD(p!['hourly_price'])));
    final notes = TextEditingController(text: '${p?['notes'] ?? ''}');
    var type = (p?['device_type'] as String?) ?? 'PS4';
    var cls = (p?['room_class'] as String?) ?? 'normal';
    var status = (p?['status'] as String?) ?? 'available';
    String? err;
    if (!context.mounted) return;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(builder: (c, set) => DialogShell(
        title: p == null ? 'إضافة Partition جديد' : 'تعديل ${p['name']}',
        subtitle: p == null ? 'غرفة جديدة بجهاز جديد — تظهر فورًا في كل الشاشات دون إعادة تشغيل' : null,
        width: 560,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHField(controller: name, label: 'رقم / اسم الـ Partition (اسم الغرفة)', autofocus: true),
          const SizedBox(height: 14),
          Text('نوع الجهاز', style: T.label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [for (final t in ['PS4', 'PS5', 'PS3', 'أخرى']) ChoiceChipX(t, selected: type == t, onTap: () => set(() => type = t))]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: PHField(controller: model, label: 'موديل الجهاز (اختياري)')),
            const SizedBox(width: 12),
            Expanded(child: PHField(controller: price, label: 'سعر الساعة (فارغ = الأساسي)', number: true)),
          ]),
          const SizedBox(height: 14),
          Text('صفة الغرفة', style: T.label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceChipX('عادية', selected: cls == 'normal', onTap: () => set(() => cls = 'normal')),
            ChoiceChipX('VIP', selected: cls == 'vip', onTap: () => set(() => cls = 'vip')),
          ]),
          if (p == null) ...[
            const SizedBox(height: 14),
            Text('الحالة الابتدائية', style: T.label),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              ChoiceChipX('متاح', selected: status == 'available', onTap: () => set(() => status = 'available')),
              ChoiceChipX('صيانة', selected: status == 'maintenance', onTap: () => set(() => status = 'maintenance')),
              ChoiceChipX('معطّل', selected: status == 'disabled', onTap: () => set(() => status = 'disabled')),
            ]),
          ],
          const SizedBox(height: 14),
          PHField(controller: notes, label: 'ملاحظات', maxLines: 2),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
          PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
            if (name.text.trim().isEmpty) return set(() => err = 'اكتب اسم الـ Partition');
            final pr = price.text.trim().isEmpty ? null : double.tryParse(price.text);
            if (price.text.trim().isNotEmpty && (pr == null || pr <= 0)) return set(() => err = 'سعر الساعة غير صحيح');
            try {
              if (p == null) {
                await PartitionRepo.create(name: name.text.trim(), deviceType: type, model: model.text.trim().isEmpty ? null : model.text.trim(), hourly: pr, roomClass: cls, status: status, notes: notes.text.trim().isEmpty ? null : notes.text.trim());
              } else {
                await PartitionRepo.update(p['id'] as int, {
                  'name': name.text.trim(),
                  'device_type': type,
                  'device_model': model.text.trim().isEmpty ? null : model.text.trim(),
                  'hourly_price': pr,
                  'room_class': cls,
                  'notes': notes.text.trim().isEmpty ? null : notes.text.trim(),
                });
              }
              bump(ref);
              if (c.mounted) Navigator.pop(c);
            } catch (e) {
              set(() => err = e.toString());
            }
          }),
        ],
      )),
    );
    for (final x in [name, model, price, notes]) {
      x.dispose();
    }
  }
}

/// تعيين أيدي التحكم الافتراضية للوحدات (v1.3.1) — كل وحدة لها يدان ثابتتان
/// تُسلَّمان تلقائيًا مع كل جلسة جديدة، ما لم يبدّلهما الموظف في نافذة بدء الجلسة.
/// أعلى القسم حقل «عدد الدراعات»: العدد الإجمالي للدراعات المرقّمة (1..N).
class _ControllersAssignment extends ConsumerStatefulWidget {
  const _ControllersAssignment();
  @override
  ConsumerState<_ControllersAssignment> createState() => _ControllersAssignmentState();
}

class _ControllersAssignmentState extends ConsumerState<_ControllersAssignment> {
  final _countCtrl = TextEditingController();
  bool _countLoaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  Future<void> _loadCount() async {
    final max = await MaintenanceRepo.maxControllerNumber();
    if (!mounted) return;
    setState(() {
      _countCtrl.text = '$max';
      _countLoaded = true;
    });
  }

  @override
  void dispose() {
    _countCtrl.dispose();
    super.dispose();
  }

  Future<void> _applyCount() async {
    final n = int.tryParse(_countCtrl.text.trim());
    if (n == null) {
      toast(context, 'اكتب عددًا صحيحًا للدراعات', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await MaintenanceRepo.setControllerCount(n);
      bump(ref);
      if (!mounted) return;
      setState(() => _busy = false);
      if (r.added > 0) {
        toast(context, 'تمت إضافة ${r.added} ${r.added == 1 ? 'دراع جديد' : 'دراعات جديدة'} — الأرقام حتى $n');
      } else if (r.removed > 0) {
        toast(context, 'تم حذف ${r.removed} ${r.removed == 1 ? 'دراع غير مستخدم' : 'دراعات غير مستخدمة'}');
      } else {
        toast(context, 'العدد كما هو — لا تغيير');
      }
      await _loadCount();
    } catch (e) {
      setState(() => _busy = false);
      if (mounted) toast(context, e.toString().replaceFirst('Exception: ', ''), error: true);
      // بعد فشل النقصان يعود الحقل إلى العدد الفعلي بدل القيمة المرفوضة.
      await _loadCount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final parts = ref.watch(partitionsProvider).valueOrNull ?? const [];
    final live = [for (final p in parts) if (toI(p['archived']) == 0) p];
    // v1.3.4: كان FutureBuilder يُنشئ future جديدًا في كل build فيعيد
    // الاشتراك ويدور في حلقة إعادة رسم لا تنتهي — تجمّد البرنامج عند
    // تطبيق عدد الدراعات 13. الآن تُقرأ الدراعات من controllersProvider
    // المربوط بـ revisionProvider (نفس نمط باقي القوائم).
    final controllersAsync = ref.watch(controllersProvider);
    return controllersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e', style: T.small.copyWith(color: C.red))),
      data: (list) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('عدد الدراعات', style: T.h3),
                const SizedBox(height: 4),
                Text('العدد الإجمالي — تُنشأ الدراعات مرقّمة من 1 إلى العدد. الزيادة تضيف أرقامًا جديدة دون مساس بالموجودة، والنقصان لا يحذف دراعًا معيّنًا لوحدة أو له سجل.',
                    style: T.small),
              ]),
            ),
            SizedBox(
              width: 110,
              child: _countLoaded
                  ? PHField(controller: _countCtrl, label: 'العدد', number: true)
                  : const SizedBox(height: 48),
            ),
            const SizedBox(width: 10),
            PHButton('تطبيق', onTap: _busy ? null : _applyCount),
          ]),
          const SizedBox(height: 20),
          const Divider(color: C.line),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('أيدي التحكم', style: T.h3),
                const SizedBox(height: 4),
                Text('التعيين الافتراضي لكل وحدة — اليدان المعيّنتان هنا تُسلَّمان تلقائيًا مع كل جلسة جديدة.',
                    style: T.small),
              ]),
            ),
            PHButton('دراع جديد', icon: Icons.add_rounded, onTap: () => _addController(context, ref, live)),
          ]),
          const SizedBox(height: 12),
          if (list.isEmpty)
            Text('لا توجد أيدي تحكم مسجلة بعد — أضف الدراعات ثم عيّنها للوحدات.',
                style: T.small.copyWith(color: C.amber))
          else
            Builder(builder: (context) {
              // احتياطي (v1.3.3): الدراعات غير المعيّنة لأي وحدة فئة مستقلة —
              // لا تُسلَّم تلقائيًا مع الجلسات أبدًا، وتُختار يدويًا فقط.
              final assigned = [for (final k in list) if (k['partition_id'] != null) k];
              final spares = [for (final k in list) if (k['partition_id'] == null) k];
              List<List<Widget>> rowsFor(List<Map<String, Object?>> items) => [
                    for (final k in items)
                      [
                        Text(MaintenanceRepo.controllerLabel(k['code']),
                            style: T.body.copyWith(fontWeight: FontWeight.w700)),
                        // مضغوط على قد المحتوى (v1.3.3): داخل Row حتى لا يملأ
                        // الخلية، فيبقى فراغ واضح بينه وبين خانة «الحالة».
                        Row(children: [
                          PHDropdown<int?>(
                            label: 'الوحدة',
                            compact: true,
                            value: k['partition_id'] as int?,
                            items: [
                              const DropdownMenuItem<int?>(value: null, child: Text('احتياطي — بدون وحدة')),
                              for (final p in live)
                                DropdownMenuItem<int?>(value: p['id'] as int, child: Text('${p['name']}')),
                            ],
                            onChanged: (v) async {
                              await MaintenanceRepo.setAssignment(k['id'] as int, v);
                              bump(ref);
                            },
                          ),
                        ]),
                        StatusPill(k['status'] == 'ok' ? 'سليمة' : 'تحتاج صيانة',
                            k['status'] == 'ok' ? C.green : C.red),
                        Text('${k['notes'] ?? ''}', style: T.small),
                      ],
                  ];
              Widget tableFor(List<Map<String, Object?>> items) => PHTable(
                    flex: const [1.1, 1.2, 1, 1.8],
                    headers: const ['رقم الدراع', 'الوحدة', 'الحالة', 'ملاحظات'],
                    rows: rowsFor(items),
                  );
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (assigned.isNotEmpty) ...[
                  Text('الأيدي المعيّنة للوحدات', style: T.label),
                  const SizedBox(height: 8),
                  tableFor(assigned),
                  const SizedBox(height: 20),
                ],
                Text('احتياطي', style: T.h3),
                const SizedBox(height: 4),
                Text(
                  'أيدي تحكم غير معيّنة لأي وحدة — لا تُسلَّم تلقائيًا مع الجلسات، وتُختار يدويًا فقط (مثلًا كبديل عند الاستبدال).',
                  style: T.small,
                ),
                const SizedBox(height: 8),
                if (spares.isEmpty)
                  Text('لا توجد أيدي احتياطية حاليًا — الدراع الجديد يُضاف احتياطيًا حتى تُعيَّن له وحدة.',
                      style: T.small.copyWith(color: C.text2))
                else
                  tableFor(spares),
              ]);
            }),
        ]);
      },
    );
  }

  Future<void> _addController(
      BuildContext context, WidgetRef ref, List<Map<String, Object?>> parts) async {
    final next = await MaintenanceRepo.nextControllerNumber();
    final code = TextEditingController(text: '$next');
    final notes = TextEditingController();
    int? pid;
    String? err;
    if (!context.mounted) return;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => DialogShell(
          title: 'دراع جديد',
          subtitle: 'تُرقَّم الدراعات تلقائيًا — الرقم المقترح هو التالي المتاح.',
          width: 440,
          child: Column(children: [
            PHField(controller: code, label: 'رقم الدراع', autofocus: true),
            const SizedBox(height: 12),
            PHDropdown<int?>(
              label: 'الوحدة',
              value: pid,
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('احتياطي — بدون وحدة')),
                for (final p in parts)
                  DropdownMenuItem<int?>(value: p['id'] as int, child: Text('${p['name']}')),
              ],
              onChanged: (v) => set(() => pid = v),
            ),
            const SizedBox(height: 12),
            PHField(controller: notes, label: 'ملاحظات'),
            if (err != null)
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(err!, style: T.small.copyWith(color: C.red))),
          ]),
          actions: [
            PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
            PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
              if (code.text.trim().isEmpty) return set(() => err = 'اكتب رقم الدراع');
              try {
                await MaintenanceRepo.addController(code.text.trim(), pid,
                    notes.text.trim().isEmpty ? null : notes.text.trim());
                bump(ref);
                if (d.mounted) Navigator.pop(d);
              } catch (e) {
                set(() => err = e.toString().replaceFirst('Exception: ', ''));
              }
            }),
          ],
        ),
      ),
    );
    code.dispose();
    notes.dispose();
  }
}
