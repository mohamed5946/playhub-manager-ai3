import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/avatars.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';

/// بروفايل المستخدم الحالي نفسه (يُفتح من دائرة الأفاتار أسفل القائمة الجانبية):
/// تغيير الاسم + تغيير كلمة المرور + اختيار الأفاتار — لكل مستخدم في بروفايله.
Future<void> showAdminProfile(BuildContext context, WidgetRef ref) async {
  final user = ref.read(currentUserProvider)!;
  final nameC = TextEditingController(text: user.username);
  final curC = TextEditingController();
  final aC = TextEditingController();
  final bC = TextEditingController();
  String? err;
  String? selectedAvatar = user.avatar;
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
          final changedAvatar = selectedAvatar != user.avatar;
          if (changedAvatar) await AuthService.setAvatar(user.id, selectedAvatar!);
          if (changedName || changedAvatar) {
            Audit.currentUser = newName;
            ref.read(currentUserProvider.notifier).state =
                AuthUser(user.id, newName, user.role, user.mustChange, selectedAvatar);
          }
          if (ctx.mounted) Navigator.pop(ctx);
          toast(context, 'تم حفظ البروفايل');
        } catch (_) {
          set(() => err = 'الاسم مستخدم بالفعل — اختر اسمًا آخر');
        }
      }

      return DialogShell(
        title: 'الملف الشخصي',
        subtitle: '${user.username} · ${Role.label(user.role)}',
        width: 460,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PHField(controller: nameC, label: 'الاسم', icon: Icons.person_rounded, autofocus: true),
          const SizedBox(height: 16),
          Text('الأفاتار', style: T.label),
          const SizedBox(height: 12),
          Row(children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: C.primary, width: 2),
                gradient: C.brand,
              ),
              alignment: Alignment.center,
              child: selectedAvatar != null && avatarAsset(selectedAvatar) != null
                  ? ClipOval(
                      child: Image.asset(avatarAsset(selectedAvatar)!, width: 64, height: 64, fit: BoxFit.cover),
                    )
                  : Text(
                      user.username.isEmpty ? '?' : user.username.substring(0, 1).toUpperCase(),
                      style: T.h3.copyWith(color: const Color(0xFF021226)),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                selectedAvatar == null ? 'الحرف الأول من اسمك — اختر شخصية من الأسفل' : 'شخصيتك: ${kAvatarLabels[selectedAvatar]!}',
                style: T.small,
              ),
            ),
          ]),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final k in avatarKeysForRole(user.role))
              GestureDetector(
                onTap: () => set(() => selectedAvatar = k),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: selectedAvatar == k ? C.primary : C.line, width: selectedAvatar == k ? 2.5 : 1.5),
                  ),
                  child: ClipOval(child: Image.asset(kAvatars[k]!, width: 56, height: 56, fit: BoxFit.cover)),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          Text('تغيير كلمة المرور (اختياري)', style: T.label),
          const SizedBox(height: 12),
          PHField(controller: curC, label: 'كلمة المرور الحالية', icon: Icons.lock_rounded, obscure: true),
          const SizedBox(height: 12),
          PHField(controller: aC, label: 'كلمة المرور الجديدة', icon: Icons.lock_reset_rounded, obscure: true),
          const SizedBox(height: 12),
          PHField(controller: bC, label: 'أعد كتابتها', icon: Icons.lock_reset_rounded, obscure: true, onSubmitted: (_) => save()),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(err!, style: T.small.copyWith(color: C.danger))),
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
