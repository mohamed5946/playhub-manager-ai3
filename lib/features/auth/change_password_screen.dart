import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';
import 'auth_scaffold.dart';

/// التغيير الإجباري لكلمة المرور عند أول دخول (القسم 4.2)
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  String? _error;
  int _shake = 0;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final err = AuthService.validateNew(_a.text, _b.text);
    if (err != null) {
      setState(() {
        _error = err;
        _shake++;
      });
      return;
    }
    final u = ref.read(currentUserProvider)!;
    await AuthService.changePassword(u.id, _a.text);
    await Audit.log('تغيير كلمة المرور عند أول دخول');
    if (!mounted) return;
    ref.read(currentUserProvider.notifier).state = u.copyWith(mustChange: false);
  }

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(currentUserProvider);
    return AuthScaffold(
      title: 'اختر كلمة مرور جديدة',
      subtitle: 'أهلًا ${u?.username ?? ''}، لازم تغيّر كلمة المرور المؤقتة قبل ما تبدأ',
      child: Shake(
        trigger: _shake,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PHField(controller: _a, label: 'كلمة المرور الجديدة', icon: Icons.lock_rounded, obscure: true, autofocus: true),
          const SizedBox(height: 14),
          PHField(controller: _b, label: 'أعد كتابتها', icon: Icons.lock_reset_rounded, obscure: true, onSubmitted: (_) => _save()),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, color: C.red, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: T.small.copyWith(color: C.red))),
              ]),
            ),
          const SizedBox(height: 24),
          PHButton('حفظ ودخول', icon: Icons.check_rounded, big: true, expand: true, onTap: _save),
          const SizedBox(height: 8),
          PHButton('رجوع', kind: BtnKind.ghost, expand: true, onTap: () => ref.read(currentUserProvider.notifier).state = null),
        ]),
      ),
    );
  }
}
