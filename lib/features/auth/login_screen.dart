import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';
import 'auth_scaffold.dart';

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

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_user.text.trim().isEmpty || _pass.text.isEmpty) {
      _fail('اكتب اسم المستخدم وكلمة المرور');
      return;
    }
    setState(() => _busy = true);
    final r = await AuthService.login(_user.text, _pass.text);
    if (!mounted) return;
    switch (r.status) {
      case LoginStatus.ok:
        Audit.currentUser = r.user!.username;
        await Audit.log('تسجيل دخول');
        ref.read(currentUserProvider.notifier).state = r.user;
        break;
      case LoginStatus.inactive:
        _fail('هذا الحساب موقوف — راجع المالك');
        break;
      case LoginStatus.badCredentials:
        _fail('اسم المستخدم أو كلمة المرور غير صحيحة');
        break;
    }
    if (mounted) setState(() => _busy = false);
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
            label: 'كلمة المرور',
            icon: Icons.lock_rounded,
            obscure: true,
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
          PHButton(_busy ? 'جارٍ التحقق...' : 'دخول', icon: Icons.arrow_back_rounded, big: true, expand: true, onTap: _busy ? null : _submit),
        ]),
      ),
    );
  }
}
