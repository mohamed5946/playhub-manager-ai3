import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/employee_repo.dart';
import '../../services/auth_service.dart';
import '../../services/export_service.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX;

/// الموظفون والحضور (v1.3.7 — نظام الموظفين المعتمد):
/// حسابات وبيانات وجدول عمل وإجازات أسبوعين وحضور وخصومات باعتماد
/// الأدمن ومرتبات وصلاحيات صفحات بـcheckbox وحذف حساب آمن.
/// الأدمن/المالك وحده يدير كل ده.
class EmployeesScreen extends ConsumerStatefulWidget {
  final bool embedded;
  const EmployeesScreen({super.key, this.embedded = false});
  @override
  ConsumerState<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends ConsumerState<EmployeesScreen> {
  String _tab = 'staff';

  static const _tabs = <(String, String)>[
    ('staff', 'الموظفون'),
    ('leaves', 'جدول الإجازات'),
    ('attendance', 'الحضور'),
    ('payroll', 'المرتبات'),
    ('alerts', 'التنبيهات'),
  ];

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final me = ref.watch(currentUserProvider)!;
    if (!Perm.employees(me.role)) {
      return const EmptyState(
          icon: Icons.lock_rounded,
          title: 'غير مصرّح',
          hint: 'إدارة الموظفين للأدمن/المالك فقط');
    }
    final content =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!widget.embedded)
        PageHeader('الموظفون والحضور',
            subtitle: 'جداول وإجازات وحضور وخصومات باعتمادك ومرتبات وصلاحيات',
            actions: [
              PHButton('موظف جديد',
                  icon: Icons.person_add_rounded, onTap: _create),
            ])
      else
        Row(children: [
          Expanded(child: Text('الموظفون والحضور', style: T.h3)),
          PHButton('موظف جديد', icon: Icons.person_add_rounded, onTap: _create),
        ]),
      const SizedBox(height: SP.lg),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final t in _tabs) ...[
            ChoiceChipX(t.$2,
                selected: _tab == t.$1,
                onTap: () => setState(() => _tab = t.$1)),
            const SizedBox(width: SP.sm),
          ],
        ]),
      ),
      const SizedBox(height: SP.xl),
      switch (_tab) {
        'leaves' => const _LeavesTab(),
        'attendance' => const _AttendanceTab(),
        'payroll' => const _PayrollTab(),
        'alerts' => const _AlertsTab(),
        _ => _staffTab(me),
      },
    ]);
    if (widget.embedded) return content;
    return ScreenPad(child: SingleChildScrollView(child: content));
  }

  Widget _staffTab(AuthUser me) {
    return FutureBuilder<List<Map<String, Object?>>>(
      future: EmployeeRepo.employees(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final staff = snap.data!;
        if (staff.isEmpty) {
          return EmptyState(
            icon: Icons.badge_rounded,
            title: 'لا يوجد موظفون بعد',
            hint: 'أنشئ أول حساب موظف بجدوله وراتبه وصلاحياته',
            actionLabel: 'موظف جديد',
            onAction: _create,
          );
        }
        return PHTable(
          flex: const [2, 1.4, 1.2, 1.2, 1.2],
          headers: const ['الموظف', 'الدور', 'الراتب', 'الحالة', 'كلمة المرور'],
          emptyTitle: 'لا يوجد موظفون بعد',
          emptyHint: 'أنشئ أول حساب موظف من زرار «موظف جديد»',
          onRowTap: (i) => _profile(staff[i]),
          rows: [
            for (final u in staff)
              [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  NameText(EmployeeRepo.displayName(u),
                      style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  Text('${u['username']}', style: T.tiny),
                ]),
                Text(Role.label('${u['role']}'),
                    style: T.small.copyWith(color: C.text)),
                Text(u['role'] == Role.admin ? '—' : egp(toD(u['salary'])),
                    style: T.small.copyWith(color: C.text)),
                StatusPill(toI(u['active']) == 1 ? 'نشط' : 'موقوف',
                    toI(u['active']) == 1 ? C.green : C.text3),
                toI(u['must_change']) == 1
                    ? const StatusPill('مؤقتة', C.amber,
                        icon: Icons.schedule_rounded)
                    : const StatusPill('محدّثة', C.green,
                        icon: Icons.check_rounded),
              ],
          ],
        );
      },
    );
  }

  // ===== إنشاء موظف =====

  Future<void> _create() async {
    final fullName = TextEditingController();
    final name = TextEditingController();
    final pass = TextEditingController();
    final salary = TextEditingController();
    var role = Role.cashier;
    var grace = 10;
    var dedKind = 'per_minute';
    final dedValue = TextEditingController();
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(
          builder: (c, set) => DialogShell(
                title: 'موظف جديد',
                subtitle:
                    'يغيّر الموظف كلمة المرور المؤقتة إجباريًا عند أول دخول، وجدوله وصلاحياته تتضبط من ملفه',
                width: 560,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PHField(
                          controller: fullName,
                          label: 'الاسم الكامل',
                          icon: Icons.badge_rounded,
                          autofocus: true),
                      const SizedBox(height: SP.md),
                      Row(children: [
                        Expanded(
                            child: PHField(
                                controller: name,
                                label: 'اسم المستخدم',
                                icon: Icons.person_rounded)),
                        const SizedBox(width: SP.md),
                        Expanded(
                            child: PHField(
                                controller: pass,
                                label: 'كلمة المرور المؤقتة',
                                icon: Icons.key_rounded)),
                      ]),
                      const SizedBox(height: SP.md),
                      Row(children: [
                        Expanded(
                            child: PHField(
                                controller: salary,
                                label: 'الراتب الشهري (ج.م)',
                                number: true)),
                        const SizedBox(width: SP.md),
                        Expanded(
                            child: PHField(
                                controller: dedValue,
                                label: 'قيمة قاعدة الخصم',
                                number: true)),
                      ]),
                      const SizedBox(height: SP.lg),
                      Text('الدور', style: T.label),
                      const SizedBox(height: SP.sm),
                      Wrap(spacing: SP.sm, children: [
                        ChoiceChipX('كاشير / موظف',
                            selected: role == Role.cashier,
                            onTap: () => set(() => role = Role.cashier)),
                        ChoiceChipX('مدير',
                            selected: role == Role.manager,
                            onTap: () => set(() => role = Role.manager)),
                      ]),
                      const SizedBox(height: SP.lg),
                      Text('فترة السماح للتأخير', style: T.label),
                      const SizedBox(height: SP.sm),
                      Wrap(spacing: SP.sm, children: [
                        for (final g in [5, 10, 15, 30])
                          ChoiceChipX('$g دقيقة',
                              selected: grace == g,
                              onTap: () => set(() => grace = g)),
                      ]),
                      const SizedBox(height: SP.lg),
                      Text('قاعدة الخصم', style: T.label),
                      const SizedBox(height: SP.sm),
                      Wrap(spacing: SP.sm, runSpacing: SP.sm, children: [
                        for (final k in [
                          'per_minute',
                          'fixed',
                          'daily_percent'
                        ])
                          ChoiceChipX(EmployeeRepo.deductionKindLabel(k),
                              selected: dedKind == k,
                              onTap: () => set(() => dedKind = k)),
                      ]),
                      const SizedBox(height: SP.sm),
                      Text(
                          'بالدقيقة وقيمتها صفر = تتحسب من الراتب. لا خصم ينزل من غير اعتمادك.',
                          style: T.tiny),
                      if (err != null)
                        Padding(
                            padding: const EdgeInsets.only(top: SP.md),
                            child: Text(err!,
                                style: T.small.copyWith(color: C.red))),
                    ]),
                actions: [
                  PHButton('إلغاء',
                      kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
                  PHButton('إنشاء', icon: Icons.check_rounded, onTap: () async {
                    if (name.text.trim().isEmpty) {
                      return set(() => err = 'اكتب اسم المستخدم');
                    }
                    if (pass.text.length < kMinPasswordLength) {
                      return set(() => err =
                          'كلمة المرور لا تقل عن $kMinPasswordLength أحرف');
                    }
                    try {
                      final id = await AuthService.createUser(
                        name.text,
                        pass.text,
                        role,
                        fullName: fullName.text.trim().isEmpty
                            ? null
                            : fullName.text.trim(),
                        salary: double.tryParse(salary.text) ?? 0,
                        hireDate: DateTime.now().millisecondsSinceEpoch,
                        graceMinutes: grace,
                        deductionKind: dedKind,
                        deductionValue: double.tryParse(dedValue.text) ?? 0,
                      );
                      await EmployeeRepo.defaultSchedule(id);
                      await EmployeeRepo.setPagePerms(
                          id,
                          kPermTemplates[
                              role == Role.manager ? 'مدير وردية' : 'كاشير']);
                      bump(ref);
                      if (c.mounted) Navigator.pop(c);
                      if (mounted) {
                        toast(context,
                            'تم إنشاء حساب ${name.text.trim()} — افتح ملفه لضبط الجدول والصلاحيات');
                      }
                    } catch (e) {
                      set(() => err = 'اسم المستخدم مستخدم بالفعل');
                    }
                  }),
                ],
              )),
    );
    for (final x in [fullName, name, pass, salary, dedValue]) {
      x.dispose();
    }
  }

  // ===== ملف الموظف =====

  Future<void> _profile(Map<String, Object?> u) async {
    await showGlassDialog<void>(
      context,
      builder: (c) => _EmployeeProfile(userId: toI(u['id'])),
    );
    bump(ref);
  }
}

Future<void> _resetPasswordDialog(
    BuildContext context, WidgetRef ref, Map<String, Object?> u) async {
  final pass = TextEditingController();
  String? err;
  await showGlassDialog<void>(
    context,
    builder: (c) => StatefulBuilder(
        builder: (c, set) => DialogShell(
              title: 'إعادة تعيين كلمة مرور ${u['username']}',
              subtitle: 'سيُجبر على اختيار كلمة جديدة عند الدخول التالي',
              width: 440,
              child: Column(children: [
                PHField(
                    controller: pass,
                    label: 'كلمة المرور الافتراضية الجديدة',
                    icon: Icons.key_rounded,
                    autofocus: true),
                if (err != null)
                  Padding(
                      padding: const EdgeInsets.only(top: SP.md),
                      child: Text(err!, style: T.small.copyWith(color: C.red))),
              ]),
              actions: [
                PHButton('إلغاء',
                    kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
                PHButton('تعيين', icon: Icons.check_rounded, onTap: () async {
                  if (pass.text.length < kMinPasswordLength) {
                    return set(() =>
                        err = 'كلمة المرور لا تقل عن $kMinPasswordLength أحرف');
                  }
                  await AuthService.resetPassword(
                      u['id'] as int, pass.text, '${u['username']}');
                  bump(ref);
                  if (c.mounted) Navigator.pop(c);
                }),
              ],
            )),
  );
  pass.dispose();
}

/// تعيين/تغيير/إزالة رقم الموظف (PIN) — الأدمن فقط.
Future<void> _setPinDialog(
    BuildContext context, WidgetRef ref, Map<String, Object?> u) async {
  final pin = TextEditingController();
  final has = u['pin_hash'] != null;
  String? err;
  await showGlassDialog<void>(
    context,
    builder: (c) => StatefulBuilder(
        builder: (c, set) => DialogShell(
              title: 'رقم الموظف (PIN) — ${u['username']}',
              subtitle: has
                  ? 'يوجد رقم موظف معيّن — إدخال رقم جديد يستبدله.'
                  : 'الدخول برقم الموظف بديل سريع لكلمة المرور — يضبطه الأدمن فقط.',
              width: 440,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PHField(
                      controller: pin,
                      label: 'رقم الموظف الجديد (4–6 أرقام)',
                      icon: Icons.pin_outlined,
                      obscure: true,
                      keyboard: TextInputType.number,
                      formatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(kMaxPinLength)
                      ],
                      autofocus: true,
                    ),
                    const SizedBox(height: SP.sm),
                    Text('يُحفظ بصمة مشفّرة فقط — لا يظهر لأحد بعد الحفظ.',
                        style: T.tiny),
                    if (err != null)
                      Padding(
                          padding: const EdgeInsets.only(top: SP.md),
                          child: Text(err!,
                              style: T.small.copyWith(color: C.red))),
                  ]),
              actions: [
                PHButton('إلغاء',
                    kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
                if (has)
                  PHButton('إزالة PIN', kind: BtnKind.danger, onTap: () async {
                    await AuthService.clearPin(u['id'] as int);
                    bump(ref);
                    if (c.mounted) Navigator.pop(c);
                  }),
                PHButton('حفظ', icon: Icons.check_rounded, onTap: () async {
                  final e = AuthService.validatePin(pin.text);
                  if (e != null) return set(() => err = e);
                  await AuthService.setPin(u['id'] as int, pin.text);
                  bump(ref);
                  if (c.mounted) Navigator.pop(c);
                }),
              ],
            )),
  );
  pin.dispose();
}

/// ملف موظف: بيانات وجدول عمل وصلاحيات صفحات وخصم يدوي وحذف حساب.
/// الضغط على صف الموظف يفتحه، وكل تعديل يتحفظ بزرار واضح.
class _EmployeeProfile extends ConsumerStatefulWidget {
  final int userId;
  const _EmployeeProfile({required this.userId});
  @override
  ConsumerState<_EmployeeProfile> createState() => _EmployeeProfileState();
}

class _EmployeeProfileState extends ConsumerState<_EmployeeProfile> {
  Map<String, Object?>? _u;
  final _fullName = TextEditingController();
  final _salary = TextEditingController();
  final _dedValue = TextEditingController();
  final _hire = TextEditingController();
  String _role = Role.cashier;
  bool _active = true;
  int _grace = 10;
  String _dedKind = 'per_minute';
  // جدول العمل: يوم ← (مفعّل، بداية، نهاية) كنص HH:MM
  final Map<int, bool> _dayOn = {};
  final Map<int, TextEditingController> _dayStart = {};
  final Map<int, TextEditingController> _dayEnd = {};
  Set<String> _perms = {};
  bool _permsCustom = false;
  String? _err;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final u = await EmployeeRepo.byId(widget.userId);
    if (u == null || !mounted) return;
    final schedule = await EmployeeRepo.scheduleOf(widget.userId);
    setState(() {
      _u = u;
      _fullName.text = '${u['full_name'] ?? ''}';
      _salary.text = toD(u['salary']) == 0 ? '' : '${toD(u['salary'])}';
      _dedValue.text =
          toD(u['deduction_value']) == 0 ? '' : '${toD(u['deduction_value'])}';
      _hire.text = u['hire_date'] == null
          ? ''
          : EmployeeRepo.dayKey(
              DateTime.fromMillisecondsSinceEpoch(toI(u['hire_date'])));
      _role = '${u['role']}';
      _active = toI(u['active']) == 1;
      _grace = toI(u['grace_minutes']);
      _dedKind = '${u['deduction_kind']}';
      for (var d = 1; d <= 7; d++) {
        final s = schedule[d];
        _dayOn[d] = s != null;
        _dayStart[d] = TextEditingController(
            text: EmployeeRepo.clockLabel(s?.$1 ?? 12 * 60));
        _dayEnd[d] = TextEditingController(
            text: EmployeeRepo.clockLabel(s?.$2 ?? 24 * 60));
      }
      final perms = AuthUser.parsePagePerms(u['page_perms']);
      _permsCustom = perms != null;
      _perms = (perms ?? kPermTemplates['كاشير']!).toSet();
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _fullName.dispose();
    _salary.dispose();
    _dedValue.dispose();
    _hire.dispose();
    for (final c in [..._dayStart.values, ..._dayEnd.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final u = _u!;
    final schedule = <int, (int, int)>{};
    for (var d = 1; d <= 7; d++) {
      if (_dayOn[d] != true) continue;
      final start = EmployeeRepo.parseClock(_dayStart[d]!.text);
      final end = EmployeeRepo.parseClock(_dayEnd[d]!.text);
      if (start == null || end == null || end <= start) {
        setState(() => _err =
            'جدول ${EmployeeRepo.weekdayNames[d - 1]}: اكتب الوقت بصيغة 16:00 والنهاية بعد البداية');
        return;
      }
      schedule[d] = (start, end);
    }
    int? hireMs;
    if (_hire.text.trim().isNotEmpty) {
      try {
        hireMs =
            EmployeeRepo.parseDay(_hire.text.trim()).millisecondsSinceEpoch;
      } catch (_) {
        setState(() => _err = 'تاريخ التعيين بصيغة 2026-12-18');
        return;
      }
    }
    await EmployeeRepo.updateEmployee(
      widget.userId,
      fullName: _fullName.text,
      salary: double.tryParse(_salary.text) ?? 0,
      hireDate: hireMs,
      graceMinutes: _grace,
      deductionKind: _dedKind,
      deductionValue: double.tryParse(_dedValue.text) ?? 0,
      role: u['role'] == Role.admin ? Role.admin : _role,
      active: _active,
    );
    if (u['role'] != Role.admin) {
      await EmployeeRepo.setSchedule(widget.userId, schedule);
      await EmployeeRepo.setPagePerms(
          widget.userId, _permsCustom ? _perms.toList() : null);
    }
    bump(ref);
    if (mounted) {
      toast(context, 'تم حفظ ملف ${EmployeeRepo.displayName(u)}');
      Navigator.pop(context);
    }
  }

  Future<void> _manualDeduction() async {
    final amount = TextEditingController();
    final reason = TextEditingController();
    String? err;
    final me = ref.read(currentUserProvider)!;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(
          builder: (c, set) => DialogShell(
                title: 'خصم على ${EmployeeRepo.displayName(_u!)}',
                subtitle: 'يظهر للموظف أول ما يفتح البرنامج بالقيمة والسبب',
                width: 440,
                child: Column(children: [
                  PHField(
                      controller: amount,
                      label: 'قيمة الخصم (ج.م)',
                      number: true,
                      autofocus: true),
                  const SizedBox(height: SP.md),
                  PHField(controller: reason, label: 'السبب'),
                  if (err != null)
                    Padding(
                        padding: const EdgeInsets.only(top: SP.md),
                        child:
                            Text(err!, style: T.small.copyWith(color: C.red))),
                ]),
                actions: [
                  PHButton('إلغاء',
                      kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
                  PHButton('تطبيق الخصم',
                      icon: Icons.money_off_rounded,
                      kind: BtnKind.danger, onTap: () async {
                    final v = double.tryParse(amount.text) ?? 0;
                    if (v <= 0) return set(() => err = 'اكتب قيمة الخصم');
                    if (reason.text.trim().isEmpty) {
                      return set(() => err = 'اكتب سبب الخصم');
                    }
                    await EmployeeRepo.manualDeduction(
                      userId: widget.userId,
                      amount: v,
                      reason: reason.text,
                      createdBy: me.id,
                    );
                    bump(ref);
                    if (c.mounted) Navigator.pop(c);
                    if (mounted) toast(context, 'تم تطبيق الخصم');
                  }),
                ],
              )),
    );
    amount.dispose();
    reason.dispose();
  }

  Future<void> _delete() async {
    final u = _u!;
    final me = ref.read(currentUserProvider)!;
    final hasHistory = await EmployeeRepo.hasHistory(widget.userId);
    if (!mounted) return;
    final ok = await confirmDialog(
      context,
      'حذف حساب ${EmployeeRepo.displayName(u)}؟',
      hasHistory
          ? 'للحساب سجلات حضور/خصومات/تشغيل، فهيتأرشف: يختفي من القوائم ولا يقدر يدخل، وسجلاته التاريخية تفضل سليمة للتقارير والمرتبات.'
          : 'الحساب مالوش أي سجلات، فهيتحذف نهائيًا مع جدوله وإجازاته ولا يمكن التراجع.',
      ok: hasHistory ? 'أرشفة الحساب' : 'حذف نهائي',
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      final result = await EmployeeRepo.deleteEmployee(widget.userId,
          currentUserId: me.id);
      bump(ref);
      if (mounted) {
        toast(
            context,
            result == 'archived'
                ? 'تمت أرشفة الحساب'
                : 'تم حذف الحساب نهائيًا');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        toast(context, e.toString().replaceFirst('Exception: ', ''),
            error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _u == null) {
      return const DialogShell(
        title: 'ملف الموظف',
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final u = _u!;
    final isAdmin = u['role'] == Role.admin;
    return DialogShell(
      title: EmployeeRepo.displayName(u),
      subtitle: '${u['username']} · ${Role.label('${u['role']}')}',
      width: 780,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: PHField(controller: _fullName, label: 'الاسم الكامل')),
          const SizedBox(width: SP.md),
          Expanded(
              child: PHField(
                  controller: _salary,
                  label: 'الراتب الشهري (ج.م)',
                  number: true)),
          const SizedBox(width: SP.md),
          Expanded(
              child: PHField(
                  controller: _hire, label: 'تاريخ التعيين (2026-12-18)')),
        ]),
        if (!isAdmin) ...[
          const SizedBox(height: SP.lg),
          Wrap(spacing: SP.sm, runSpacing: SP.sm, children: [
            ChoiceChipX('كاشير / موظف',
                selected: _role == Role.cashier,
                onTap: () => setState(() => _role = Role.cashier)),
            ChoiceChipX('مدير',
                selected: _role == Role.manager,
                onTap: () => setState(() => _role = Role.manager)),
            ChoiceChipX(_active ? 'الحساب نشط' : 'الحساب موقوف',
                selected: _active,
                onTap: () => setState(() => _active = !_active)),
          ]),
          const SizedBox(height: SP.xl),
          Text('جدول العمل الأسبوعي', style: T.h3),
          const SizedBox(height: SP.sm),
          Text(
              'عدّله أي وقت أسبوعيًا أو شهريًا — الحضور والتأخير والانصراف بيتحسبوا منه.',
              style: T.tiny),
          const SizedBox(height: SP.md),
          for (var d = 1; d <= 7; d++)
            Padding(
              padding: const EdgeInsets.only(bottom: SP.sm),
              child: Row(children: [
                SizedBox(
                  width: 150,
                  child: Row(children: [
                    Checkbox(
                      value: _dayOn[d] ?? false,
                      onChanged: (v) => setState(() => _dayOn[d] = v ?? false),
                    ),
                    Expanded(
                        child: Text(EmployeeRepo.weekdayNames[d - 1],
                            style: T.body, softWrap: true)),
                  ]),
                ),
                Expanded(
                    child: PHField(
                        controller: _dayStart[d]!, label: 'من (16:00)')),
                const SizedBox(width: SP.md),
                Expanded(
                    child:
                        PHField(controller: _dayEnd[d]!, label: 'إلى (24:00)')),
              ]),
            ),
          const SizedBox(height: SP.lg),
          Text('فترة السماح للتأخير', style: T.label),
          const SizedBox(height: SP.sm),
          Wrap(spacing: SP.sm, children: [
            for (final g in [5, 10, 15, 30])
              ChoiceChipX('$g دقيقة',
                  selected: _grace == g,
                  onTap: () => setState(() => _grace = g)),
          ]),
          const SizedBox(height: SP.lg),
          Text('قاعدة الخصم', style: T.label),
          const SizedBox(height: SP.sm),
          Row(children: [
            Wrap(spacing: SP.sm, children: [
              for (final k in ['per_minute', 'fixed', 'daily_percent'])
                ChoiceChipX(EmployeeRepo.deductionKindLabel(k),
                    selected: _dedKind == k,
                    onTap: () => setState(() => _dedKind = k)),
            ]),
            const SizedBox(width: SP.md),
            Expanded(
                child: PHField(
                    controller: _dedValue,
                    label: 'قيمة القاعدة (صفر بالدقيقة = من الراتب)',
                    number: true)),
          ]),
          const SizedBox(height: SP.xl),
          Text('صلاحيات الصفحات', style: T.h3),
          const SizedBox(height: SP.sm),
          Text(
              'فعّل الصفحات اللي الموظف يشوفها — الباقي يختفي من قائمته تمامًا.',
              style: T.tiny),
          const SizedBox(height: SP.md),
          Wrap(spacing: SP.sm, runSpacing: SP.sm, children: [
            for (final t in kPermTemplates.entries)
              ChoiceChipX('قالب ${t.key}', selected: false, onTap: () {
                setState(() {
                  _perms = t.value.toSet();
                  _permsCustom = true;
                });
              }),
            ChoiceChipX('صلاحيات الدور الافتراضية',
                selected: !_permsCustom,
                onTap: () => setState(() => _permsCustom = false)),
          ]),
          const SizedBox(height: SP.md),
          Wrap(
            spacing: SP.lg,
            runSpacing: SP.sm,
            children: [
              for (final p in kPagePerms)
                SizedBox(
                  width: 210,
                  child: Row(children: [
                    Checkbox(
                      value: _permsCustom && _perms.contains(p.$1),
                      onChanged: (v) => setState(() {
                        _permsCustom = true;
                        if (v == true) {
                          _perms.add(p.$1);
                        } else {
                          _perms.remove(p.$1);
                        }
                      }),
                    ),
                    Expanded(child: Text(p.$2, style: T.body, softWrap: true)),
                  ]),
                ),
            ],
          ),
        ],
        if (_err != null)
          Padding(
              padding: const EdgeInsets.only(top: SP.md),
              child: Text(_err!, style: T.small.copyWith(color: C.red))),
      ]),
      actions: [
        if (!isAdmin) ...[
          PHButton('حذف الحساب',
              icon: Icons.delete_rounded, kind: BtnKind.danger, onTap: _delete),
          PHButton('إعادة تعيين كلمة المرور',
              icon: Icons.lock_reset_rounded,
              kind: BtnKind.soft,
              onTap: () => _resetPasswordDialog(context, ref, u)),
          PHButton(u['pin_hash'] != null ? 'تغيير PIN' : 'تعيين PIN',
              icon: Icons.pin_outlined,
              kind: BtnKind.soft,
              onTap: () => _setPinDialog(context, ref, u)),
          PHButton('خصم يدوي',
              icon: Icons.money_off_rounded,
              kind: BtnKind.soft,
              onTap: _manualDeduction),
        ],
        PHButton('إلغاء',
            kind: BtnKind.ghost, onTap: () => Navigator.pop(context)),
        PHButton('حفظ', icon: Icons.check_rounded, onTap: _save),
      ],
    );
  }
}

/// جدول إجازات أسبوعين قدام: مين إجازة يوم كذا، إضافة وحذف.
class _LeavesTab extends ConsumerWidget {
  const _LeavesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(revisionProvider);
    final today = DateTime.now();
    final from = EmployeeRepo.dayKey(today);
    final to = EmployeeRepo.dayKey(today.add(const Duration(days: 13)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Text(
              'من ${fmtIsoDay(from)} إلى ${fmtIsoDay(to)} — أسبوعان قدام',
              style: T.bodyDim,
              softWrap: true),
        ),
        PHButton('إضافة إجازة',
            icon: Icons.event_busy_rounded, onTap: () => _add(context, ref)),
      ]),
      const SizedBox(height: SP.lg),
      FutureBuilder<List<Map<String, Object?>>>(
        future: EmployeeRepo.leavesBetween(from, to),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final leaves = snap.data!;
          if (leaves.isEmpty) {
            return EmptyState(
              icon: Icons.event_available_rounded,
              title: 'لا إجازات في الأسبوعين الجايين',
              hint:
                  'حدد إجازة أي موظف بيومها، ويوم الإجازة لا تأخير ولا غياب عليه',
              actionLabel: 'إضافة إجازة',
              onAction: () => _add(context, ref),
            );
          }
          return PHTable(
            flex: const [2, 1.6, 2, 0.8],
            headers: const ['الموظف', 'يوم الإجازة', 'ملاحظة', ''],
            rows: [
              for (final l in leaves)
                [
                  NameText(EmployeeRepo.displayName(l),
                      style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                      '${EmployeeRepo.weekdayNames[EmployeeRepo.parseDay('${l['day']}').weekday - 1]} ${fmtIsoDay('${l['day']}')}',
                      style: T.small.copyWith(color: C.text)),
                  Text('${l['note'] ?? '—'}', style: T.small, softWrap: true),
                  IconBtn(Icons.delete_rounded,
                      tooltip: 'حذف الإجازة', color: C.red, onTap: () async {
                    final ok = await confirmDialog(context, 'حذف الإجازة؟',
                        'إجازة ${EmployeeRepo.displayName(l)} يوم ${fmtIsoDay('${l['day']}')} هتتمسح من الجدول.',
                        ok: 'حذف', danger: true);
                    if (!ok) return;
                    await EmployeeRepo.removeLeave(toI(l['id']));
                    bump(ref);
                  }),
                ],
            ],
          );
        },
      ),
    ]);
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final staff = (await EmployeeRepo.employees())
        .where((u) => u['role'] != Role.admin)
        .toList();
    if (!context.mounted) return;
    if (staff.isEmpty) {
      toast(context, 'أنشئ موظفًا أولًا', error: true);
      return;
    }
    int? userId = toI(staff.first['id']);
    var day = DateTime.now().add(const Duration(days: 1));
    final note = TextEditingController();
    final me = ref.read(currentUserProvider)!;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(
          builder: (c, set) => DialogShell(
                title: 'إضافة إجازة',
                width: 460,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PHDropdown<int>(
                        label: 'الموظف',
                        value: userId,
                        items: [
                          for (final u in staff)
                            DropdownMenuItem(
                                value: toI(u['id']),
                                child: Text(EmployeeRepo.displayName(u))),
                        ],
                        onChanged: (v) => set(() => userId = v),
                      ),
                      const SizedBox(height: SP.md),
                      Row(children: [
                        Expanded(
                            child: Text(
                                '${EmployeeRepo.weekdayNames[day.weekday - 1]} ${fmtDate(day.millisecondsSinceEpoch)}',
                                style: T.body)),
                        PHButton('اختيار اليوم',
                            icon: Icons.calendar_month_rounded,
                            kind: BtnKind.soft, onTap: () async {
                          final picked = await showDatePicker(
                            context: c,
                            initialDate: day,
                            firstDate: DateTime.now()
                                .subtract(const Duration(days: 30)),
                            lastDate:
                                DateTime.now().add(const Duration(days: 365)),
                          );
                          if (picked != null) set(() => day = picked);
                        }),
                      ]),
                      const SizedBox(height: SP.md),
                      PHField(controller: note, label: 'ملاحظة (اختياري)'),
                    ]),
                actions: [
                  PHButton('إلغاء',
                      kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
                  PHButton('حفظ الإجازة', icon: Icons.check_rounded,
                      onTap: () async {
                    if (userId == null) return;
                    await EmployeeRepo.addLeave(
                        userId!, EmployeeRepo.dayKey(day),
                        note:
                            note.text.trim().isEmpty ? null : note.text.trim(),
                        createdBy: me.id);
                    bump(ref);
                    if (c.mounted) Navigator.pop(c);
                  }),
                ],
              )),
    );
    note.dispose();
  }
}

/// سجل الحضور الكامل: دخول وخروج وتأخير وانصراف مبكر وغياب.
class _AttendanceTab extends ConsumerWidget {
  const _AttendanceTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(revisionProvider);
    return FutureBuilder<List<Map<String, Object?>>>(
      future: EmployeeRepo.attendanceLog(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data!;
        if (rows.isEmpty) {
          return const EmptyState(
            icon: Icons.fact_check_rounded,
            title: 'لا سجل حضور بعد',
            hint: 'الحضور يتسجل تلقائيًا أول ما الموظف يفتح البرنامج بحسابه',
          );
        }
        String statusLabel(Map<String, Object?> r) => switch (r['status']) {
              'late' => 'متأخر ${toI(r['late_minutes'])} دقيقة',
              'early_leave' => 'انصرف بدري ${toI(r['early_minutes'])} دقيقة',
              'absent' => 'غائب',
              _ => 'حاضر',
            };
        Color statusColor(Map<String, Object?> r) => switch (r['status']) {
              'late' => C.warning,
              'early_leave' => C.warning,
              'absent' => C.danger,
              _ => C.success,
            };
        return PHTable(
          flex: const [2, 1.6, 1.2, 1.2, 1.6],
          headers: const ['الموظف', 'اليوم', 'الحضور', 'الانصراف', 'الحالة'],
          rows: [
            for (final r in rows)
              [
                NameText(EmployeeRepo.displayName(r),
                    style: T.body.copyWith(fontWeight: FontWeight.w700)),
                Text(fmtIsoDay('${r['day']}'),
                    style: T.small.copyWith(color: C.text)),
                Text(r['check_in'] == null ? '—' : fmtTime(toI(r['check_in'])),
                    style: T.small.copyWith(color: C.text)),
                Text(
                    r['check_out'] == null ? '—' : fmtTime(toI(r['check_out'])),
                    style: T.small.copyWith(color: C.text)),
                StatusPill(statusLabel(r), statusColor(r)),
              ],
          ],
        );
      },
    );
  }
}

/// مرتبات الشهر: الراتب والخصومات المعتمدة والصافي، مع تقرير شهري.
class _PayrollTab extends ConsumerStatefulWidget {
  const _PayrollTab();
  @override
  ConsumerState<_PayrollTab> createState() => _PayrollTabState();
}

class _PayrollTabState extends ConsumerState<_PayrollTab> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  Future<void> _export(List<Map<String, Object?>> rows) async {
    final title = 'مرتبات ${kMonthNames[_month.month - 1]} ${_month.year}';
    final path = await ExportService.printable(
      title,
      const ['الموظف', 'الراتب', 'الخصومات', 'الصافي'],
      [
        for (final r in rows)
          [
            EmployeeRepo.displayName(r),
            egp(toD(r['salary'])),
            egp(toD(r['deductions_total'])),
            egp(toD(r['net'])),
          ],
      ],
    );
    await ExportService.open(path);
    if (mounted) toast(context, 'تم إنشاء تقرير المرتبات الشهري');
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        IconBtn(Icons.chevron_right_rounded,
            tooltip: 'الشهر السابق',
            onTap: () => setState(
                () => _month = DateTime(_month.year, _month.month - 1))),
        const SizedBox(width: SP.md),
        Text('${kMonthNames[_month.month - 1]} ${_month.year}', style: T.h3),
        const SizedBox(width: SP.md),
        IconBtn(Icons.chevron_left_rounded,
            tooltip: 'الشهر التالي',
            onTap: () => setState(
                () => _month = DateTime(_month.year, _month.month + 1))),
      ]),
      const SizedBox(height: SP.lg),
      FutureBuilder<List<Map<String, Object?>>>(
        future: EmployeeRepo.payroll(_month.year, _month.month),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = snap.data!;
          if (rows.isEmpty) {
            return const EmptyState(
              icon: Icons.payments_rounded,
              title: 'لا موظفون بعد',
              hint: 'المرتبات تظهر هنا بعد إنشاء حسابات الموظفين ورواتبهم',
            );
          }
          final totalNet = rows.fold<double>(0, (a, r) => a + toD(r['net']));
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PHTable(
                  flex: const [2, 1.4, 1.6, 1.4],
                  headers: const [
                    'الموظف',
                    'الراتب',
                    'الخصومات المعتمدة',
                    'الصافي'
                  ],
                  rows: [
                    for (final r in rows)
                      [
                        NameText(EmployeeRepo.displayName(r),
                            style:
                                T.body.copyWith(fontWeight: FontWeight.w700)),
                        Text(egp(toD(r['salary'])),
                            style: T.small.copyWith(color: C.text)),
                        Text(
                            '${egp(toD(r['deductions_total']))} (${toI(r['deductions_count'])})',
                            style: T.small.copyWith(
                                color: toD(r['deductions_total']) > 0
                                    ? C.danger
                                    : C.text)),
                        Text(egp(toD(r['net'])),
                            style: T.body.copyWith(
                                color: C.success, fontWeight: FontWeight.w800)),
                      ],
                  ],
                ),
                const SizedBox(height: SP.lg),
                Row(children: [
                  Expanded(
                      child:
                          Text('إجمالي الصافي: ${egp(totalNet)}', style: T.h3)),
                  PHButton('تقرير شهري',
                      icon: Icons.print_rounded,
                      kind: BtnKind.soft,
                      onTap: () => _export(rows)),
                ]),
              ]);
        },
      ),
    ]);
  }
}

/// تنبيهات الأدمن: تأخير وانصراف مبكر وغياب، باعتماد/رفض الخصم
/// المقترح. فتح التبويب يعلّمها مقروءة فتختفي من العداد وتفضل هنا.
class _AlertsTab extends ConsumerStatefulWidget {
  const _AlertsTab();
  @override
  ConsumerState<_AlertsTab> createState() => _AlertsTabState();
}

class _AlertsTabState extends ConsumerState<_AlertsTab> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await EmployeeRepo.markNotificationsSeen();
      if (mounted) bump(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final me = ref.watch(currentUserProvider)!;
    return FutureBuilder<List<Map<String, Object?>>>(
      future: EmployeeRepo.notifications(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data!;
        if (rows.isEmpty) {
          return const EmptyState(
            icon: Icons.notifications_off_rounded,
            title: 'لا تنبيهات موظفين',
            hint: 'التأخير والانصراف المبكر والغياب هيظهروا هنا أول ما يحصلوا',
          );
        }
        return Column(children: [
          for (var i = 0; i < rows.length; i++)
            Staggered(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: SP.md),
                child: Glass(
                  padding: const EdgeInsets.all(SP.card),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          switch (rows[i]['kind']) {
                            'late' => Icons.schedule_rounded,
                            'early' => Icons.logout_rounded,
                            _ => Icons.person_off_rounded,
                          },
                          color: rows[i]['kind'] == 'absence'
                              ? C.danger
                              : C.warning,
                        ),
                        const SizedBox(width: SP.md),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Expanded(
                                      child: Text('${rows[i]['title']}',
                                          style: T.body.copyWith(
                                              fontWeight: FontWeight.w800),
                                          softWrap: true)),
                                  if (toI(rows[i]['seen']) == 0)
                                    const StatusPill('جديد', C.warning),
                                ]),
                                const SizedBox(height: SP.xs),
                                Text('${rows[i]['detail']}',
                                    style: T.small, softWrap: true),
                                Text(fmtDateTime(toI(rows[i]['created_at'])),
                                    style: T.tiny),
                              ]),
                        ),
                        const SizedBox(width: SP.md),
                        if (rows[i]['deduction_status'] == 'pending')
                          Wrap(spacing: SP.sm, runSpacing: SP.sm, children: [
                            PHButton('اعتماد الخصم',
                                icon: Icons.check_rounded,
                                kind: BtnKind.success, onTap: () async {
                              await EmployeeRepo.decideDeduction(
                                  toI(rows[i]['deduction_id']),
                                  approve: true,
                                  decidedBy: me.id);
                              bump(ref);
                              if (context.mounted) {
                                toast(context, 'تم اعتماد الخصم');
                              }
                            }),
                            PHButton('رفض (مستأذن)',
                                icon: Icons.close_rounded,
                                kind: BtnKind.soft, onTap: () async {
                              await EmployeeRepo.decideDeduction(
                                  toI(rows[i]['deduction_id']),
                                  approve: false,
                                  decidedBy: me.id);
                              bump(ref);
                              if (context.mounted) {
                                toast(context,
                                    'تم رفض الخصم — لن ينزل على الموظف');
                              }
                            }),
                          ])
                        else if (rows[i]['deduction_status'] == 'approved')
                          const StatusPill('الخصم معتمد', C.danger)
                        else if (rows[i]['deduction_status'] == 'rejected')
                          const StatusPill('الخصم مرفوض', C.success),
                      ]),
                ),
              ),
            ),
        ]);
      },
    );
  }
}
