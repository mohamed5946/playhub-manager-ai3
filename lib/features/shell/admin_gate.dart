import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';

/// نافذة فتح الإعدادات: اختيار حساب أدمن ثم إدخال كلمة مروره.
/// إن لم توجد حسابات أدمن في قاعدة البيانات، يُستخدم مفتاح الإعدادات
/// القديم (admin_hash) كبديل احتياطي.
Future<bool> askAdminPassword(BuildContext context, WidgetRef ref,
    {String reason = 'اختر حساب أدمن وأدخل كلمة مروره لفتح الإعدادات'}) async {
  final rows = await AuthService.users();
  final admins = rows.where((u) => u['role'] == Role.admin && toI(u['active']) == 1).toList();

  final c = TextEditingController();
  String? err;
  String? chosen = admins.isEmpty ? null : admins.first['username'] as String;
  final ok = await showGlassDialog<bool>(
    context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Future<void> go() async {
        if (admins.isEmpty) {
          if (AuthService.verifyAdminPassword(c.text)) {
            Navigator.pop(ctx, true);
          } else {
            await Audit.log('محاولة فاشلة لفتح الإعدادات', entity: 'settings');
            set(() => err = 'كلمة المرور غير صحيحة');
            c.clear();
          }
          return;
        }
        final name = chosen ?? '';
        final r = await AuthService.login(name, c.text);
        if (r.status == LoginStatus.ok && r.user!.role == Role.admin) {
          Navigator.pop(ctx, true);
        } else {
          await Audit.log('محاولة فاشلة لفتح الإعدادات', entity: 'settings', after: {'user': name});
          set(() => err = 'كلمة المرور غير صحيحة');
          c.clear();
        }
      }

      return DialogShell(
        title: 'إعدادات الأدمن',
        subtitle: reason,
        width: 430,
        child: Column(children: [
          if (admins.isNotEmpty)
            PHDropdown<String>(
              label: 'حساب الأدمن',
              value: chosen,
              items: [for (final a in admins) DropdownMenuItem<String>(value: a['username'] as String, child: Text('${a['username']}'))],
              onChanged: (v) => set(() => chosen = v),
            )
          else
            Text('لا توجد حسابات أدمن — يُستخدم مفتاح الإعدادات القديم', style: T.small),
          const SizedBox(height: 12),
          PHField(controller: c, label: 'كلمة المرور', icon: Icons.admin_panel_settings_rounded, obscure: true, autofocus: true, onSubmitted: (_) => go(), errorText: err),
        ]),
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(ctx, false)),
          PHButton('فتح', icon: Icons.lock_open_rounded, onTap: go),
        ],
      );
    }),
  );
  c.dispose();
  if (ok == true) {
    ref.read(settingsUnlockedProvider.notifier).state = true;
    await Audit.log('فتح الإعدادات', entity: 'settings');
  }
  return ok == true;
}
