import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/maintenance_repo.dart';
import '../../repos/session_repo.dart';

/// نافذة «تفاصيل يد التحكم» (v1.3.1): تُفتح بالضغط على مستطيل يد التحكم في
/// بطاقة الجلسة الجارية. تعرض بيانات اليد وجلساتها الحالية، وتتيح استبدالها
/// مع توثيق السبب — يُسجَّل الاستبدال في التقارير ← الصيانة، وتُعلَّم اليد
/// المستبدَلة «تحتاج صيانة» فلا تُسلَّم مجددًا حتى تُغلق تذكرتها.
Future<void> showControllerDetails(
  BuildContext context,
  WidgetRef ref,
  Map<String, Object?> controller,
  Map<String, Object?> session,
) async {
  await showGlassDialog<void>(
    context,
    builder: (_) => _ControllerDialog(controller: controller, session: session),
  );
}

class _ControllerDialog extends ConsumerStatefulWidget {
  final Map<String, Object?> controller;
  final Map<String, Object?> session;
  const _ControllerDialog({required this.controller, required this.session});
  @override
  ConsumerState<_ControllerDialog> createState() => _ControllerDialogState();
}

class _ControllerDialogState extends ConsumerState<_ControllerDialog> {
  List<Map<String, Object?>> _replacements = [];
  int? _replacementId;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  final _reason = TextEditingController();

  int get _cid => widget.controller['id'] as int;
  int get _pid => toI(widget.session['partition_id']);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final others = MaintenanceRepo.sessionControllerIds(widget.session).where((e) => e != _cid).toList();
    final reps = await MaintenanceRepo.availableReplacements(excludePartitionId: _pid, excludeIds: others);
    if (!mounted) return;
    setState(() {
      _replacements = reps;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _swap() async {
    if (_replacementId == null) return setState(() => _error = 'اختر يد التحكم البديلة');
    if (_reason.text.trim().isEmpty) return setState(() => _error = 'اكتب سبب الاستبدال');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await MaintenanceRepo.swapController(
        oldControllerId: _cid,
        newControllerId: _replacementId!,
        partitionId: _pid,
        sessionId: widget.session['id'] as int,
        reason: _reason.text.trim(),
      );
      bump(ref);
      if (mounted) {
        Navigator.pop(context);
        toast(context, 'تم الاستبدال وتسجيل المشكلة في التقارير');
      }
    } catch (e) {
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = widget.session;
    final faulty = c['status'] != 'ok';
    final partitionName = c['partition_name'] as String? ?? 'احتياطي — بدون وحدة';
    return DialogShell(
      title: 'تفاصيل يد التحكم',
      subtitle: MaintenanceRepo.controllerLabel(c['code']),
      width: 520,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _row('الرقم', MaintenanceRepo.controllerLabel(c['code'])),
        _row('الوحدة', partitionName),
        Row(children: [
          Text('الحالة', style: T.label),
          const Spacer(),
          StatusPill(faulty ? 'تحتاج صيانة' : 'سليمة', faulty ? C.red : C.green),
        ]),
        const SizedBox(height: 10),
        _row('الجلسة الحالية',
            '${s['customer_name'] ?? 'بدون عميل'} — ${SType.label('${s['type']}')} · ${s['players']} ${toI(s['players']) == 1 ? 'لاعب' : 'لاعبين'}'),
        if (c['notes'] != null && '${c['notes']}'.isNotEmpty) ...[
          const SizedBox(height: 10),
          _row('ملاحظات', '${c['notes']}'),
        ],
        if (faulty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: C.red.withOpacity(.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: C.red.withOpacity(.3)),
            ),
            child: Text('هذه اليد مُعلَّمة «تحتاج صيانة» ولن تُسلَّم مجددًا حتى تُغلق تذكرتها من مركز الصيانة.',
                style: T.small.copyWith(color: C.red)),
          ),
        ],
        const SizedBox(height: 20),
        const Divider(color: C.line),
        const SizedBox(height: 16),
        Text('استبدال يد التحكم', style: T.h3),
        const SizedBox(height: 6),
        Text('يُستخدم عند طلب العميل يدًا أخرى بسبب مشكلة في اليد الحالية. يُسجَّل الاستبدال والسبب في التقارير.',
            style: T.small),
        const SizedBox(height: 14),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_replacements.isEmpty)
          Text('لا توجد يد تحكم بديلة متاحة حاليًا.', style: T.small.copyWith(color: C.amber))
        else
          PHDropdown<int?>(
            label: 'يد التحكم البديلة',
            value: _replacementId,
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('— اختر البديلة —')),
              for (final r in _replacements)
                DropdownMenuItem<int?>(
                  value: r['id'] as int,
                  child: Text(
                      '${MaintenanceRepo.controllerLabel(r['code'])} — ${r['partition_name'] as String? ?? 'احتياطي'}'),
                ),
            ],
            onChanged: (v) => setState(() => _replacementId = v),
          ),
        const SizedBox(height: 12),
        PHField(controller: _reason, label: 'سبب الاستبدال', maxLines: 2),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_error!, style: T.small.copyWith(color: C.red)),
          ),
      ]),
      actions: [
        PHButton('إغلاق', kind: BtnKind.ghost, onTap: () => Navigator.pop(context)),
        PHButton('استبدال يد التحكم',
            icon: Icons.swap_horiz_rounded, onTap: _busy || _loading || _replacements.isEmpty ? null : _swap),
      ],
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          SizedBox(width: 130, child: Text(label, style: T.label)),
          Expanded(child: Text(value, style: T.body)),
        ]),
      );
}
