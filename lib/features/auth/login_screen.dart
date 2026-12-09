import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';
import 'auth_scaffold.dart';
import 'password_recovery_dialog.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  String? _error;
  int _shake = 0;
  bool _busy = false;
  bool _pinMode = false;

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_user.text.trim().isEmpty || _pass.text.isEmpty) {
      _fail(_pinMode ? 'اكتب اسم المستخدم ورقم الموظف' : 'اكتب اسم المستخدم وكلمة المرور');
      return;
    }
    if (_pinMode && (_pass.text.length < kMinPinLength || _pass.text.length > kMaxPinLength)) {
      _fail('رقم الموظف من $kMinPinLength إلى $kMaxPinLength أرقام');
      return;
    }
    setState(() => _busy = true);
    final r = _pinMode
        ? await AuthService.loginWithPin(_user.text, _pass.text)
        : await AuthService.login(_user.text, _pass.text);
    if (!mounted) return;
    switch (r.status) {
      case LoginStatus.ok:
        Audit.currentUser = r.user!.username;
        await Audit.log(_pinMode ? 'تسجيل دخول برقم الموظف' : 'تسجيل دخول');
        ref.read(currentUserProvider.notifier).state = r.user;
        break;
      case LoginStatus.inactive:
        _fail('هذا الحساب موقوف — راجع المالك');
        break;
      case LoginStatus.noPin:
        _fail('لم يُعيَّن رقم موظف (PIN) لهذا الحساب — راجع الأدمن');
        break;
      case LoginStatus.badCredentials:
        _fail(_pinMode ? 'رقم الموظف غير صحيح' : 'اسم المستخدم أو كلمة المرور غير صحيحة');
        break;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _forgotPassword() async {
    await showGlassDialog<bool>(context, builder: (_) => const PasswordRecoveryDialog());
  }

  void _fail(String m) => setState(() {
        _error = m;
        _shake++;
        _busy = false;
      });

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'مرحبًا بعودتك',
      subtitle: 'سجّل الدخول لبدء الوردية',
      child: Shake(
        trigger: _shake,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PHField(
            controller: _user,
            label: 'اسم المستخدم',
            icon: Icons.person_rounded,
            autofocus: true,
            onSubmitted: (_) => FocusScope.of(context).nextFocus(),
          ),
          const SizedBox(height: 14),
          PHField(
            controller: _pass,
            label: _pinMode ? 'رقم الموظف (PIN)' : 'كلمة المرور',
            icon: _pinMode ? Icons.pin_outlined : Icons.lock_rounded,
            obscure: true,
            keyboard: _pinMode ? TextInputType.number : null,
            formatters: _pinMode
                ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(kMaxPinLength)]
                : null,
            onSubmitted: (_) => _submit(),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            child: _error == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Row(children: [
                      const Icon(Icons.error_outline_rounded, color: C.red, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_error!, style: T.small.copyWith(color: C.red))),
                    ]),
                  ),
          ),
          const SizedBox(height: 24),
          PHButton(_busy ? 'جارٍ التحقق...' : (_pinMode ? 'دخول برقم الموظف' : 'دخول'),
              icon: Icons.arrow_back_rounded, big: true, expand: true, onTap: _busy ? null : _submit),
          const SizedBox(height: 12),
          if (!_pinMode)
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              PHButton('نسيت كلمة المرور؟', kind: BtnKind.ghost, onTap: _busy ? null : _forgotPassword),
            ]),
          const SizedBox(height: 12),
          Row(children: const [
            Expanded(child: Divider(color: C.line)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text('أو', style: TextStyle(color: C.text3, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
            Expanded(child: Divider(color: C.line)),
          ]),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            PHButton(_pinMode ? 'الدخول بكلمة المرور' : 'دخول برقم الموظف PIN',
                icon: _pinMode ? Icons.lock_rounded : Icons.pin_outlined,
                kind: BtnKind.soft,
                onTap: _busy
                    ? null
                    : () => setState(() {
                          _pinMode = !_pinMode;
                          _pass.clear();
                          _error = null;
                        })),
          ]),
        ]),
      ),
    );
  }
}
