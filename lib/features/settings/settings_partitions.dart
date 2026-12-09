import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/settings.dart';
import '../../providers.dart';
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
