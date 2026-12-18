import 'package:flutter/material.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../services/developer_invite_config.dart';
import 'developer_screen.dart';

/// تحقق كود دعوة وضع المطوّر — مقارنة ثابتة الزمن، والفراغات
/// حوالين الكود لا معنى لها. كود غلط لا يكشف أي شيء عن محتوى
/// صفحة Developer.
bool verifyDeveloperInviteCode(String input) {
  final a = input.trim();
  const b = kDeveloperInviteCode;
  if (a.length != b.length) return false;
  var r = 0;
  for (var i = 0; i < a.length; i++) {
    r |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return r == 0;
}

/// زرار «تفعيل وضع المطوّر» الهادي + حوار كود الدعوة: كود صح
/// يفتح صفحة Developer المستقلة بره الإعدادات، والخروج منها
/// يقفلها (لا حالة مفتوحة تفضل وراها). كود غلط ما يفتحش حاجة.
/// بعد 5 محاولات غلط يتقفل الحوار.
Future<void> openDeveloperMode(BuildContext context) async {
  final ok = await showGlassDialog<bool>(
    context,
    builder: (_) => const _InviteDialog(),
  );
  if (ok != true || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const DeveloperScreen()),
  );
  await Audit.log('قفل وضع المطوّر عند الخروج من الصفحة');
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog();
  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _code = TextEditingController();
  String? _err;
  int _attempts = 0;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _go() {
    if (verifyDeveloperInviteCode(_code.text)) {
      Audit.log('فتح وضع المطوّر بكود الدعوة');
      Navigator.pop(context, true);
      return;
    }
    _attempts++;
    Audit.log('محاولة فتح وضع المطوّر بكود غلط');
    if (_attempts >= 5) {
      Navigator.pop(context, false);
    } else {
      setState(() => _err = 'الكود غير صحيح');
      _code.clear();
    }
  }

  @override
  Widget build(BuildContext context) => DialogShell(
        title: 'تفعيل وضع المطوّر',
        subtitle: 'اكتب كود الدعوة',
        width: 400,
        actions: [
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(context, false)),
          PHButton('تفعيل', icon: Icons.developer_mode_rounded, onTap: _go),
        ],
        child: PHField(
          controller: _code,
          label: 'كود الدعوة',
          icon: Icons.vpn_key_rounded,
          obscure: true,
          autofocus: true,
          errorText: _err,
          onSubmitted: (_) => _go(),
        ),
      );
}

/// الزرار الهادي اللي بيظهر في صفحة الدخول.
class DeveloperModeButton extends StatelessWidget {
  const DeveloperModeButton({super.key});

  @override
  Widget build(BuildContext context) => PHButton(
        'تفعيل وضع المطوّر',
        kind: BtnKind.ghost,
        icon: Icons.developer_mode_rounded,
        onTap: () => openDeveloperMode(context),
      );
}
