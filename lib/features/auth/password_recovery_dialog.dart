import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../services/auth_service.dart';
import '../../services/recovery_service.dart';

/// استعادة كلمة مرور المالك من شاشة الدخول — بلا بريد ولا رسائل.
///
/// 3 مراحل: إدخال كود الاستعادة (من قائمة الأكواد المتغيّرة، أو الكود
/// المتغيّر القديم، أو الكود الرئيسي) ← كلمة مرور جديدة إجبارية ← إن
/// كان الكود متغيّرًا من النظام القديم يُعرض الكود الجديد مرة واحدة.
/// كود القائمة يُستخدم مرة واحدة ثم يُستهلك؛ الكود الرئيسي يبقى صالحًا.
class PasswordRecoveryDialog extends ConsumerStatefulWidget {
  const PasswordRecoveryDialog({super.key});

  @override
  ConsumerState<PasswordRecoveryDialog> createState() => _PasswordRecoveryDialogState();
}

class _PasswordRecoveryDialogState extends ConsumerState<PasswordRecoveryDialog> {
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();

  /// 0: إدخال الكود، 1: كلمة المرور الجديدة، 2: عرض الكود الجديد.
  int _phase = 0;
  RecoveryCodeKind? _kind;
  String? _newVariableCode;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _verifyCode() async {
    if (_code.text.trim().isEmpty) {
      setState(() => _error = 'اكتب كود الاستعادة');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final kind = await RecoveryService.verifyRecoveryCode(_code.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (kind == null) {
      final locked = await RecoveryService.isRecoveryLocked();
      setState(() => _error = locked
          ? 'الاستعادة مقفلة مؤقتًا بعد محاولات خاطئة — حاول بعد 15 دقيقة'
          : 'كود الاستعادة غير صحيح');
      return;
    }
    setState(() {
      _kind = kind;
      _phase = 1;
      _error = null;
    });
  }

  Future<void> _saveNewPassword() async {
    final err = AuthService.validateNew(_password.text, _confirmation.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final newCode = await RecoveryService.completeRecovery(kind: _kind!, newPassword: _password.text, usedCode: _code.text);
      if (!mounted) return;
      setState(() => _busy = false);
      if (newCode != null) {
        setState(() {
          _newVariableCode = newCode;
          _phase = 2;
        });
        return;
      }
      toast(context, 'تم تغيير كلمة مرور المالك — سجّل دخولك بالكلمة الجديدة');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) toast(context, 'تم نسخ الكود');
  }

  @override
  Widget build(BuildContext context) {
    return DialogShell(
      title: 'استعادة كلمة مرور المالك',
      width: 480,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_phase == 0) ...[
          Text(
            'أدخل كود استعادة من قائمة الأكواد المتغيّرة (ملف secret.txt)، أو الكود المتغيّر القديم (يُستخدم مرة واحدة)، أو الكود الرئيسي (يبقى صالحًا بعد كل استخدام). 5 محاولات خاطئة تقفل الاستعادة 15 دقيقة.',
            style: T.small,
          ),
          const SizedBox(height: 16),
          PHField(
            controller: _code,
            label: 'كود الاستعادة',
            hint: 'XXXX-XXXX-XXXX-XXXX',
            icon: Icons.vpn_key_rounded,
            autofocus: true,
            onSubmitted: (_) => _verifyCode(),
          ),
        ],
        if (_phase == 1) ...[
          Text(
            _kind == RecoveryCodeKind.variable
                ? 'تم التحقق بالكود المتغيّر — اكتب كلمة مرور جديدة للمالك. بعد الحفظ سيُعرض كود استعادة جديد مرة واحدة.'
                : _kind == RecoveryCodeKind.variableList
                    ? 'تم التحقق بكود من قائمة الأكواد المتغيّرة — اكتب كلمة مرور جديدة للمالك. بعد الحفظ سيُستهلك هذا الكود ولن يقبل مرة أخرى.'
                    : 'تم التحقق بالكود الرئيسي — اكتب كلمة مرور جديدة للمالك. الكود الرئيسي يبقى صالحًا.',
            style: T.small,
          ),
          const SizedBox(height: 16),
          PHField(controller: _password, label: 'كلمة المرور الجديدة', icon: Icons.lock_rounded, obscure: true, autofocus: true),
          const SizedBox(height: 14),
          PHField(controller: _confirmation, label: 'تأكيد كلمة المرور الجديدة', icon: Icons.lock_reset_rounded, obscure: true, onSubmitted: (_) => _saveNewPassword()),
        ],
        if (_phase == 2) ...[
          Text(
            'تم تغيير كلمة مرور المالك. هذا كود الاستعادة المتغيّر الجديد — احفظه الآن، لن يُعرض مرة أخرى:',
            style: T.small.copyWith(color: C.amber),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: C.cyan.withOpacity(.4)),
            ),
            child: Row(children: [
              Expanded(
                child: SelectableText(
                  _newVariableCode ?? '',
                  key: const Key('new-variable-recovery-code'),
                  textAlign: TextAlign.center,
                  style: T.num(17, w: FontWeight.w800),
                ),
              ),
              IconBtn(Icons.copy_rounded, tooltip: 'نسخ الكود', onTap: () => _copyCode(_newVariableCode ?? '')),
            ]),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: T.small.copyWith(color: C.red)),
        ],
      ]),
      actions: [
        if (_phase == 2)
          PHButton('تم، سأحفظ الكود', icon: Icons.check_circle_rounded, onTap: () {
            toast(context, 'تم تغيير كلمة مرور المالك — سجّل دخولك بالكلمة الجديدة');
            Navigator.of(context).pop(true);
          })
        else ...[
          PHButton('إلغاء', kind: BtnKind.ghost, onTap: _busy ? null : () => Navigator.of(context).pop(false)),
          PHButton(_phase == 0 ? 'تحقق من الكود' : 'حفظ كلمة المرور',
              icon: Icons.key_rounded, onTap: _busy ? null : (_phase == 0 ? _verifyCode : _saveNewPassword)),
        ],
      ],
    );
  }
}
