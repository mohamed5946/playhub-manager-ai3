import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/maintenance_repo.dart';

/// مركز الصيانة: أعطال الأجهزة والدراعات (القسم 11.2)
class MaintenanceScreen extends ConsumerStatefulWidget {
  const MaintenanceScreen({super.key});
  @override
  ConsumerState<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends ConsumerState<MaintenanceScreen> {
  String _view = 'tickets';

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final user = ref.watch(currentUserProvider)!;
    final can = Perm.manageMaintenance(user.role);
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('مركز الصيانة', subtitle: 'الجهاز في الصيانة لا تُفتح عليه جلسات، والدراع المعطّل لا يُخصَّص', actions: [
          Seg<String>(items: const [('tickets', 'التذاكر'), ('controllers', 'الدراعات')], value: _view, onChanged: (v) => setState(() => _view = v)),
          if (can) PHButton(_view == 'tickets' ? 'تذكرة عطل' : 'دراع جديد', icon: Icons.add_rounded, onTap: _view == 'tickets' ? _ticket : _controller),
        ]),
        Expanded(child: SingleChildScrollView(child: _view == 'tickets' ? _tickets(can) : _controllers())),
      ]),
    );
  }

  Widget _tickets(bool can) => FutureBuilder<List<Map<String, Object?>>>(
        future: MaintenanceRepo.tickets(),
        builder: (c, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          return PHTable(
            flex: const [1.4, 1.2, 2, 1.2, 1, 1, 1.2],
            headers: const ['الجهاز / الدراع', 'النوع', 'الوصف', 'الفني', 'التكلفة', 'الحالة', ''],
            rows: [
              for (final t in s.data!)
                [
                  Text('${t['partition_name'] ?? t['controller_code'] ?? '-'}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  Text('${t['kind']}', style: T.small.copyWith(color: C.text)),
                  Text('${t['description'] ?? ''}', style: T.small, maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text('${t['technician'] ?? '-'}', style: T.small),
                  Text(t['status'] == 'closed' ? egp(toD(t['cost'])) : '-', style: T.num(14, w: FontWeight.w600)),
                  StatusPill(t['status'] == 'open' ? 'مفتوحة' : 'مُغلقة', t['status'] == 'open' ? C.amber : C.green),
                  t['status'] == 'open' && can ? PHButton('إغلاق', kind: BtnKind.soft, onTap: () => _closeTicket(t)) : const SizedBox(),
                ],
            ],
          );
        },
      );

  Widget _controllers() => FutureBuilder<List<Map<String, Object?>>>(
        future: MaintenanceRepo.controllers(),
        builder: (c, s) {
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          return PHTable(
            flex: const [1.4, 1.6, 1.2, 2],
            headers: const ['رقم الدراع', 'الجهاز المرتبط', 'الحالة', 'ملاحظات'],
            rows: [
              for (final k in s.data!)
                [
                  Text('${k['code']}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  Text('${k['partition_name'] ?? '-'}', style: T.small.copyWith(color: C.text)),
                  StatusPill(k['status'] == 'ok' ? 'سليم' : 'معطّل', k['status'] == 'ok' ? C.green : C.red),
                  Text('${k['notes'] ?? ''}', style: T.small),
                ],
            ],
          );
        },
      );

  Future<void> _ticket() async {
    final parts = ref.read(partitionsProvider).valueOrNull ?? const [];
    final ctrls = await MaintenanceRepo.controllers();
    if (!mounted) return;
    int? pid;
    int? cid;
    final kind = TextEditingController(text: 'عطل');
    final desc = TextEditingController();
    final tech = TextEditingController();
    var put = true;
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: 'تذكرة عطل جديدة',
        width: 520,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHDropdown<int?>(label: 'الجهاز / الغرفة', value: pid, items: [const DropdownMenuItem<int?>(value: null, child: Text('— بدون —')), for (final p in parts) DropdownMenuItem<int?>(value: p['id'] as int, child: Text('${p['name']}'))], onChanged: (v) => set(() => pid = v)),
          const SizedBox(height: 12),
          PHDropdown<int?>(label: 'الدراع', value: cid, items: [const DropdownMenuItem<int?>(value: null, child: Text('— بدون —')), for (final k in ctrls) DropdownMenuItem<int?>(value: k['id'] as int, child: Text('${k['code']}'))], onChanged: (v) => set(() => cid = v)),
          const SizedBox(height: 12),
          PHField(controller: kind, label: 'نوع العطل (أنالوج / بطارية / ...)'),
          const SizedBox(height: 12),
          PHField(controller: desc, label: 'الوصف', maxLines: 2),
          const SizedBox(height: 12),
          PHField(controller: tech, label: 'الفني المسؤول'),
          if (pid != null) Row(children: [Expanded(child: Text('نقل الجهاز لوضع الصيانة (يمنع الجلسات)', style: T.body)), Checkbox(value: put, activeColor: C.electric, onChanged: (v) => set(() => put = v ?? false))]),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('فتح التذكرة', icon: Icons.check_rounded, onTap: () async {
            if (pid == null && cid == null) return set(() => err = 'اختر جهازًا أو دراعًا');
            try {
              await MaintenanceRepo.open(partitionId: pid, controllerId: cid, kind: kind.text.trim().isEmpty ? 'عطل' : kind.text.trim(), description: desc.text.trim(), technician: tech.text.trim().isEmpty ? null : tech.text.trim(), putInMaintenance: put);
              bump(ref);
              if (d.mounted) Navigator.pop(d);
            } catch (e) {
              set(() => err = e.toString().replaceFirst('Exception: ', ''));
            }
          }),
        ],
      )),
    );
    for (final x in [kind, desc, tech]) {
      x.dispose();
    }
  }

  Future<void> _closeTicket(Map<String, Object?> t) async {
    final cost = TextEditingController(text: '0');
    await showGlassDialog<void>(
      context,
      builder: (d) => DialogShell(
        title: 'إغلاق التذكرة',
        subtitle: 'يعود الجهاز متاحًا إن لم تكن هناك تذاكر أخرى مفتوحة عليه',
        width: 420,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHField(controller: cost, label: 'تكلفة الإصلاح (ج.م)', number: true, autofocus: true),
          const SizedBox(height: 10),
          // v1.3.6 — التكلفة تُخصم من الخزنة دائمًا، حتى بلا وردية مفتوحة.
          Text('التكلفة تُخصم من الخزنة (الوردية المفتوحة، أو الخزنة الثابتة إن لم توجد وردية).',
              style: T.small.copyWith(color: C.text2)),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('إغلاق', icon: Icons.check_rounded, kind: BtnKind.success, onTap: () async {
            await MaintenanceRepo.close(t['id'] as int, double.tryParse(cost.text) ?? 0,
                userId: ref.read(currentUserProvider)!.id);
            bump(ref);
            if (d.mounted) Navigator.pop(d);
          }),
        ],
      ),
    );
    cost.dispose();
  }

  Future<void> _controller() async {
    final parts = ref.read(partitionsProvider).valueOrNull ?? const [];
    final code = TextEditingController();
    final notes = TextEditingController();
    int? pid;
    await showGlassDialog<void>(
      context,
      builder: (d) => StatefulBuilder(builder: (d, set) => DialogShell(
        title: 'دراع جديد',
        width: 440,
        child: Column(children: [
          PHField(controller: code, label: 'رقم تعريف الدراع (مثال: C-01)', autofocus: true),
          const SizedBox(height: 12),
          PHDropdown<int?>(label: 'الجهاز المرتبط', value: pid, items: [const DropdownMenuItem<int?>(value: null, child: Text('— بدون —')), for (final p in parts) DropdownMenuItem<int?>(value: p['id'] as int, child: Text('${p['name']}'))], onChanged: (v) => set(() => pid = v)),
          const SizedBox(height: 12),
          PHField(controller: notes, label: 'ملاحظات'),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(d)),
          PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
            if (code.text.trim().isEmpty) return;
            await MaintenanceRepo.addController(code.text.trim(), pid, notes.text.trim().isEmpty ? null : notes.text.trim());
            bump(ref);
            if (d.mounted) Navigator.pop(d);
          }),
        ],
      )),
    );
    code.dispose();
    notes.dispose();
  }
}
