import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';

/// نافذة طلب باسورد الأدمن قبل عرض أي محتوى في الإعدادات (القسم 5.2)
Future<bool> askAdminPassword(BuildContext context, WidgetRef ref, {String reason = 'أدخل كلمة مرور الأدمن لفتح الإعدادات'}) async {
  final c = TextEditingController();
  String? err;
  final ok = await showGlassDialog<bool>(
    context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Future<void> go() async {
        if (AuthService.verifyAdminPassword(c.text)) {
          Navigator.pop(ctx, true);
        } else {
          await Audit.log('محاولة فاشلة لفتح الإعدادات', entity: 'settings');
          set(() => err = 'كلمة المرور غير صحيحة');
          c.clear();
        }
      }

      return DialogShell(
        title: 'إعدادات الأدمن',
        subtitle: reason,
        width: 430,
        child: Column(children: [
          PHField(controller: c, label: 'كلمة مرور الأدمن', icon: Icons.admin_panel_settings_rounded, obscure: true, autofocus: true, onSubmitted: (_) => go(), errorText: err),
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
