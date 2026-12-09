import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../data/database.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX;

/// الموظفون والصلاحيات — الأدمن وحده ينشئ الحسابات ويعيد تعيين الباسورد (القسم 4)
class EmployeesScreen extends ConsumerStatefulWidget {
  final bool embedded;
  const EmployeesScreen({super.key, this.embedded = false});
  @override
  ConsumerState<EmployeesScreen> createState() => _EmployeesScreenState();
}

class _EmployeesScreenState extends ConsumerState<EmployeesScreen> {
  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final me = ref.watch(currentUserProvider)!;
    final body = FutureBuilder<List<Map<String, Object?>>>(
      future: AuthService.users(),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        return PHTable(
          flex: const [1.6, 1.4, 1.2, 1.2, 2.2],
          headers: const ['اسم المستخدم', 'الدور', 'الحالة', 'كلمة المرور', ''],
          rows: [
            for (final u in snap.data!)
              [
                Text('${u['username']}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                Text(Role.label('${u['role']}'), style: T.small.copyWith(color: C.text)),
                StatusPill(toI(u['active']) == 1 ? 'نشط' : 'موقوف', toI(u['active']) == 1 ? C.green : C.text3),
                toI(u['must_change']) == 1 ? const StatusPill('مؤقتة', C.amber, icon: Icons.schedule_rounded) : const StatusPill('محدّثة', C.green, icon: Icons.check_rounded),
                Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: [
                  PHButton('إعادة تعيين', icon: Icons.lock_reset_rounded, kind: BtnKind.soft, onTap: () => _reset(u)),
                  // رقم الموظف (PIN) — v1.3.3: يضبطه الأدمن لكل موظف من هنا.
                  PHButton(u['pin_hash'] != null ? 'تغيير PIN' : 'تعيين PIN',
                      icon: Icons.pin_outlined, kind: BtnKind.soft, onTap: () => _setPin(u)),
                  if (u['id'] != me.id)
                    IconBtn(toI(u['active']) == 1 ? Icons.block_rounded : Icons.check_circle_rounded,
                        tooltip: toI(u['active']) == 1 ? 'إيقاف الحساب' : 'تفعيل', color: toI(u['active']) == 1 ? C.red : C.green, onTap: () async {
                      await AppDb.db.update('users', {'active': toI(u['active']) == 1 ? 0 : 1}, where: 'id = ?', whereArgs: [u['id']]);
                      await Audit.log(toI(u['active']) == 1 ? 'إيقاف حساب' : 'تفعيل حساب', entity: 'user:${u['username']}');
                      bump(ref);
                    }),
                ]),
              ],
          ],
        );
      },
    );
    if (widget.embedded) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Expanded(child: Text('حسابات الموظفين', style: T.h3)), PHButton('موظف جديد', icon: Icons.person_add_rounded, onTap: _create)]),
        const SizedBox(height: 14),
        body,
      ]);
    }
    return ScreenPad(
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageHeader('الموظفون والصلاحيات', subtitle: 'الأدمن يعرّف ويُسعّر — الموظف يشغّل ويبيع', actions: [PHButton('موظف جديد', icon: Icons.person_add_rounded, onTap: _create)]),
          body,
        ]),
      ),
    );
  }

  Future<void> _create() async {
    final name = TextEditingController();
    final pass = TextEditingController();
    String role = Role.cashier;
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(builder: (c, set) => DialogShell(
        title: 'حساب موظف جديد',
        subtitle: 'يغيّر الموظف كلمة المرور المؤقتة إجباريًا عند أول دخول',
        width: 460,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHField(controller: name, label: 'اسم المستخدم (مثال: محمد)', icon: Icons.person_rounded, autofocus: true),
          const SizedBox(height: 12),
          PHField(controller: pass, label: 'كلمة المرور الافتراضية المؤقتة', icon: Icons.key_rounded),
          const SizedBox(height: 16),
          Text('الدور', style: T.label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceChipX('كاشير / موظف', selected: role == Role.cashier, onTap: () => set(() => role = Role.cashier)),
            ChoiceChipX('مدير', selected: role == Role.manager, onTap: () => set(() => role = Role.manager)),
          ]),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
          PHButton('إنشاء', icon: Icons.check_rounded, onTap: () async {
            if (name.text.trim().isEmpty) return set(() => err = 'اكتب اسم المستخدم');
            if (pass.text.length < kMinPasswordLength) return set(() => err = 'كلمة المرور لا تقل عن $kMinPasswordLength أحرف');
            try {
              await AuthService.createUser(name.text, pass.text, role);
              bump(ref);
              if (c.mounted) Navigator.pop(c);
            } catch (e) {
              set(() => err = 'اسم المستخدم مستخدم بالفعل');
            }
          }),
        ],
      )),
    );
    name.dispose();
    pass.dispose();
  }

  Future<void> _reset(Map<String, Object?> u) async {
    final pass = TextEditingController();
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(builder: (c, set) => DialogShell(
        title: 'إعادة تعيين كلمة مرور ${u['username']}',
        subtitle: 'سيُجبر على اختيار كلمة جديدة عند الدخول التالي',
        width: 440,
        child: Column(children: [
          PHField(controller: pass, label: 'كلمة المرور الافتراضية الجديدة', icon: Icons.key_rounded, autofocus: true),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
          PHButton('تعيين', icon: Icons.check_rounded, onTap: () async {
            if (pass.text.length < kMinPasswordLength) return set(() => err = 'كلمة المرور لا تقل عن $kMinPasswordLength أحرف');
            await AuthService.resetPassword(u['id'] as int, pass.text, '${u['username']}');
            bump(ref);
            if (c.mounted) Navigator.pop(c);
          }),
        ],
      )),
    );
    pass.dispose();
  }

  /// تعيين/تغيير/إزالة رقم الموظف (PIN) — الأدمن فقط (القسم 4.4).
  Future<void> _setPin(Map<String, Object?> u) async {
    final pin = TextEditingController();
    final has = u['pin_hash'] != null;
    String? err;
    await showGlassDialog<void>(
      context,
      builder: (c) => StatefulBuilder(builder: (c, set) => DialogShell(
        title: 'رقم الموظف (PIN) — ${u['username']}',
        subtitle: has ? 'يوجد رقم موظف معيّن — إدخال رقم جديد يستبدله.' : 'الدخول برقم الموظف بديل سريع لكلمة المرور — يضبطه الأدمن فقط.',
        width: 440,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHField(
            controller: pin,
            label: 'رقم الموظف الجديد (4–6 أرقام)',
            icon: Icons.pin_outlined,
            obscure: true,
            keyboard: TextInputType.number,
            formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(kMaxPinLength)],
            autofocus: true,
          ),
          const SizedBox(height: 8),
          Text('يُحفظ بصمة مشفّرة فقط — لا يظهر لأحد بعد الحفظ.', style: T.tiny),
          if (err != null)
            Padding(padding: const EdgeInsets.only(top: 10), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c)),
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
}
