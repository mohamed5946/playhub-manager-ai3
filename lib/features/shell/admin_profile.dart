import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';

/// صفحة بروفايل الأدمن (تُفتح من دائرة الأفاتار أسفل القائمة الجانبية):
/// تغيير الاسم + تغيير كلمة المرور — لحساب المستخدم الحالي نفسه.
Future<void> showAdminProfile(BuildContext context, WidgetRef ref) async {
  final user = ref.read(currentUserProvider)!;
  final nameC = TextEditingController(text: user.username);
  final curC = TextEditingController();
  final aC = TextEditingController();
  final bC = TextEditingController();
  String? err;
  await showGlassDialog<void>(
    context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Future<void> save() async {
        final newName = nameC.text.trim();
        if (newName.isEmpty) return set(() => err = 'اكتب الاسم');
        final wantsPass = aC.text.isNotEmpty || bC.text.isNotEmpty;
        if (wantsPass) {
          final r = await AuthService.login(user.username, curC.text);
          if (r.status != LoginStatus.ok) return set(() => err = 'كلمة المرور الحالية غير صحيحة');
          final e = AuthService.validateNew(aC.text, bC.text);
          if (e != null) return set(() => err = e);
        }
        try {
          var changedName = false;
          if (newName != user.username) {
            await AuthService.renameUser(user.id, newName);
            changedName = true;
          }
          if (wantsPass) await AuthService.changePassword(user.id, aC.text);
          if (changedName) {
            Audit.currentUser = newName;
            ref.read(currentUserProvider.notifier).state = AuthUser(user.id, newName, user.role, user.mustChange);
          }
          if (ctx.mounted) Navigator.pop(ctx);
          toast(context, 'تم حفظ البروفايل');
        } catch (_) {
          set(() => err = 'الاسم مستخدم بالفعل — اختر اسمًا آخر');
        }
      }

      return DialogShell(
        title: 'بروفايل الأدمن',
        subtitle: '${user.username} · ${Role.label(user.role)}',
        width: 460,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHField(controller: nameC, label: 'الاسم', icon: Icons.person_rounded, autofocus: true),
          const SizedBox(height: 20),
          Text('تغيير كلمة المرور (اختياري)', style: T.label),
          const SizedBox(height: 12),
          PHField(controller: curC, label: 'كلمة المرور الحالية', icon: Icons.lock_rounded, obscure: true),
          const SizedBox(height: 12),
          PHField(controller: aC, label: 'كلمة المرور الجديدة', icon: Icons.lock_reset_rounded, obscure: true),
          const SizedBox(height: 12),
          PHField(controller: bC, label: 'أعد كتابتها', icon: Icons.lock_reset_rounded, obscure: true, onSubmitted: (_) => save()),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: T.small.copyWith(color: C.red))),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx)),
          PHButton('حفظ', icon: Icons.check_rounded, onTap: save),
        ],
      );
    }),
  );
  nameC.dispose();
  curC.dispose();
  aC.dispose();
  bC.dispose();
}
