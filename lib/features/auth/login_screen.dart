import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';
import '../../services/fingerprint_service.dart';
import '../developer/developer_gate.dart';
import 'auth_scaffold.dart' show Shake;
import 'login_scene.dart';
import 'password_recovery_dialog.dart';

/// صفحة الدخول المعتمدة (18 ديسمبر 2026) زي المعاينة بالظبط:
/// دراع واقعي بعينين بتتابع الماوس، خلفية متحركة خفيفة، ستة لعيبة
/// مندمجين، كارت زجاجي Apple، ليبلات عائمة على خط الحقل، مقياس
/// قوة باسورد، رسالة غلط محددة، وانتقال نجاح 500ms يطير فيه
/// اللعيبة لزواياهم وتتبدل الخلفية لخلفية البرنامج الزرقاء.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with TickerProviderStateMixin {
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _passFocus = FocusNode();
  String? _error;
  int _shake = 0;
  bool _busy = false;
  bool _pinMode = false;
  bool _fpAvailable = false;
  bool _showPass = false;
  bool _passFocused = false;
  final ValueNotifier<Offset> _mouse = ValueNotifier(Offset.zero);
  int _failed = 0;
  int _lockSeconds = 0;
  Timer? _lockTimer;
  AuthUser? _pendingUser;

  late final AnimationController _scene =
      AnimationController(vsync: this, duration: const Duration(seconds: 14))
        ..repeat();
  late final AnimationController _mood = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450));
  late final AnimationController _fly = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500));
  double _moodSign = 0; // -1 غلط، +1 صح

  @override
  void initState() {
    super.initState();
    _passFocus.addListener(() {
      if (mounted) setState(() => _passFocused = _passFocus.hasFocus);
    });
    _checkFingerprint();
  }

  Future<void> _checkFingerprint() async {
    if (!Settings.getB('fingerprint_enabled')) return;
    final ok = await FingerprintService().isAvailable();
    if (mounted) setState(() => _fpAvailable = ok);
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _mouse.dispose();
    _scene.dispose();
    _mood.dispose();
    _fly.dispose();
    _user.dispose();
    _pass.dispose();
    _passFocus.dispose();
    super.dispose();
  }

  /// نجاح الدخول: خضار يغمر + اللعيبة يطيروا لزواياهم في 500ms
  /// والخلفية تتبدل لخلفية البرنامج، وبعدها dashboard على طول.
  Future<void> _succeed(AuthUser user) async {
    _pendingUser = user;
    _moodSign = 1;
    _scene.stop();
    await Future.wait([
      _mood.forward(from: 0),
      _fly.forward(from: 0),
    ]);
    if (!mounted) return;
    ref.read(currentUserProvider.notifier).state = _pendingUser;
  }

  Future<void> _loginFingerprint() async {
    if (_busy || _lockSeconds > 0) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final typed = _user.text.trim();
    String username;
    if (typed.isNotEmpty) {
      if (!await AuthService.isAdminUser(typed)) {
        _fail('البصمة لحساب الأدمن فقط — استخدم كلمة المرور');
        return;
      }
      username = typed;
    } else {
      final resolved = await AuthService.resolveFingerprintAdmin();
      if (resolved == null) {
        _fail('لا يوجد حساب أدمن نشط — سجّل الدخول بكلمة المرور');
        return;
      }
      username = resolved;
    }
    final ok = await FingerprintService().authenticate();
    if (!ok) {
      _fail('تعذّرت البصمة — استخدم كلمة المرور');
      return;
    }
    final r = await AuthService.loginAsOwnerViaBiometric(username);
    if (!mounted) return;
    switch (r.status) {
      case LoginStatus.ok:
        Audit.currentUser = r.user!.username;
        await Audit.log('تسجيل دخول بالبصمة');
        await Settings.set('last_fp_admin', r.user!.username);
        _user.text = r.user!.username;
        await _succeed(r.user!);
        break;
      case LoginStatus.inactive:
        _fail('هذا الحساب موقوف — راجع المالك');
        break;
      default:
        _fail('تعذّرت البصمة — استخدم كلمة المرور');
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_lockSeconds > 0) {
      _fail('محاولات كتير غلط — استنى $_lockSeconds ثانية وحاول تاني',
          countFailure: false);
      return;
    }
    if (_user.text.trim().isEmpty || _pass.text.isEmpty) {
      _fail(
          _pinMode
              ? 'اكتب اسم المستخدم ورقم الموظف'
              : 'اكتب اسم المستخدم وكلمة المرور',
          countFailure: false);
      return;
    }
    if (_pinMode &&
        (_pass.text.length < kMinPinLength ||
            _pass.text.length > kMaxPinLength)) {
      _fail('رقم الموظف من $kMinPinLength إلى $kMaxPinLength أرقام',
          countFailure: false);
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
        await _succeed(r.user!);
        break;
      case LoginStatus.inactive:
        _fail('هذا الحساب موقوف — راجع المالك', countFailure: false);
        break;
      case LoginStatus.noPin:
        _fail('لم يُعيَّن رقم موظف (PIN) لهذا الحساب — راجع الأدمن',
            countFailure: false);
        break;
      case LoginStatus.badUsername:
        _fail('اسم المستخدم غير صحيح');
        break;
      case LoginStatus.badPassword:
        _fail(_pinMode ? 'رقم الموظف غير صحيح' : 'كلمة المرور غير صحيحة');
        break;
      case LoginStatus.badCredentials:
        _fail('اسم المستخدم غير صحيح');
        break;
    }
    if (mounted && _pendingUser == null) setState(() => _busy = false);
  }

  Future<void> _forgotPassword() async {
    await showGlassDialog<bool>(context,
        builder: (_) => const PasswordRecoveryDialog());
  }

  void _fail(String m, {bool countFailure = true}) {
    if (countFailure) {
      _failed++;
      if (_failed >= 5) {
        _failed = 0;
        _lockSeconds = 30;
        _lockTimer?.cancel();
        _lockTimer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!mounted) return t.cancel();
          setState(() => _lockSeconds--);
          if (_lockSeconds <= 0) t.cancel();
        });
        m = 'محاولات كتير غلط — الدخول مقفول 30 ثانية';
      }
    }
    _moodSign = -1;
    _mood.forward(from: 0).then((_) {
      if (mounted && _pendingUser == null) _mood.reverse();
    });
    setState(() {
      _error = m;
      _shake++;
      _busy = false;
    });
  }

  TextDirection _dirOf(String v) {
    for (final ch in v.runes) {
      if (ch >= 0x590 && ch <= 0x8FF) return TextDirection.rtl;
      if ((ch >= 0x41 && ch <= 0x5A) || (ch >= 0x61 && ch <= 0x7A)) {
        return TextDirection.ltr;
      }
    }
    return TextDirection.rtl;
  }

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(R.m),
          borderSide: BorderSide(color: c, width: w),
        );
    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.auto,
      filled: true,
      fillColor: Colors.black.withOpacity(.55),
      prefixIcon: Icon(icon, size: 20, color: C.text3),
      suffixIcon: suffix,
      enabledBorder: border(C.lineHi),
      focusedBorder: border(C.primary, 1.6),
      errorBorder: border(C.danger),
      focusedErrorBorder: border(C.danger, 1.6),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      backgroundColor: C.bg,
      body: MouseRegion(
        onHover: (e) {
          final size = MediaQuery.sizeOf(context);
          final next = Offset(
            (e.position.dx / size.width * 2 - 1).clamp(-1, 1),
            (e.position.dy / size.height * 2 - 1).clamp(-1, 1),
          );
          // الماوس يحرّك المشهد والدراع بس، من غير إعادة بناء الكارت.
          if ((next - _mouse.value).distance > .03) _mouse.value = next;
        },
        child: Stack(children: [
          // الخلفية واللعيبة في بنّائين منفصلين: أنيميشن المشهد لا
          // يعيد بناء الكارت الزجاجي ولا بلوره في كل إطار (سبب اللاج).
          Positioned.fill(
            child: AnimatedBuilder(
              animation: Listenable.merge([_scene, _mood, _fly, _mouse]),
              builder: (context, _) {
                final mood = _moodSign * _mood.value;
                final fly = Curves.easeInOutCubic.transform(_fly.value);
                return Stack(children: [
                  Positioned.fill(
                    child: LoginSceneBackground(
                      phase: reduceMotion ? 0.0 : _scene.value,
                      mouse: _mouse.value,
                      errorGlow: mood < 0 ? -mood : 0,
                      successGlow: mood > 0 ? mood : 0,
                    ),
                  ),
                  if (fly > 0)
                    Positioned.fill(
                      child: Opacity(
                        opacity: fly,
                        child: AuroraBackground(
                          backgroundImage: appBackgroundImage(),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  Positioned.fill(
                    child: LoginPlayers(
                      phase: reduceMotion ? 0.0 : _scene.value,
                      mouse: _mouse.value,
                      fly: fly,
                      mood: mood,
                    ),
                  ),
                ]);
              },
            ),
          ),
          Center(
            child: AnimatedBuilder(
              animation: Listenable.merge([_mood, _fly]),
              builder: (context, _) => _card(
                context,
                _moodSign * _mood.value,
                Curves.easeInOutCubic.transform(_fly.value),
              ),
            ),
          ),
          const Positioned(
            left: 14,
            top: 12,
            child: DeveloperModeButton(),
          ),
        ]),
      ),
    );
  }

  Widget _card(BuildContext context, double mood, double fly) {
    final size = MediaQuery.sizeOf(context);
    final cardW = (size.width * .92).clamp(300.0, 430.0);
    final strength = passwordStrength(_pass.text);
    return Opacity(
      opacity: 1 - fly,
      child: Transform.scale(
        scale: 1 - fly * .06,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: cardW,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ValueListenableBuilder<Offset>(
                valueListenable: _mouse,
                builder: (context, mouse, _) => LoginController(
                  width: size.width < 420 ? size.width * .645 : 269,
                  mouse: mouse,
                  eyesClosed: _passFocused,
                  mood: mood,
                ),
              ),
              Transform.translate(
                offset: const Offset(0, -26),
                child: Shake(
                  trigger: _shake,
                  child: Glass(
                    blur: true,
                    radius: R.xl,
                    padding: const EdgeInsets.fromLTRB(26, 34, 26, 24),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('PlayHub Manager',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w800,
                                  color: C.text)),
                          const SizedBox(height: 4),
                          Text('أهلًا بيك تاني، سجّل دخولك وكمّل شغلك',
                              textAlign: TextAlign.center, style: T.small),
                          const SizedBox(height: 16),
                          Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (final (icon, color) in [
                                  (Icons.change_history_rounded, C.success),
                                  (Icons.circle_outlined, C.danger),
                                  (Icons.close_rounded, C.primary),
                                  (
                                    Icons.crop_square_rounded,
                                    const Color(0xFFBF5AF2)
                                  ),
                                ])
                                  Container(
                                    margin: const EdgeInsets.symmetric(
                                        horizontal: 4),
                                    padding: const EdgeInsets.all(7),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(.06),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: C.line),
                                    ),
                                    child: Icon(icon, size: 17, color: color),
                                  ),
                              ]),
                          const SizedBox(height: 18),
                          TextField(
                            key: const Key('login-username'),
                            controller: _user,
                            autofocus: true,
                            textDirection: _dirOf(_user.text),
                            textAlign: _dirOf(_user.text) == TextDirection.rtl
                                ? TextAlign.right
                                : TextAlign.left,
                            style: T.body,
                            cursorColor: C.primary,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _passFocus.requestFocus(),
                            decoration: _decoration(
                                'اسم المستخدم', Icons.person_rounded),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            key: const Key('login-password'),
                            controller: _pass,
                            focusNode: _passFocus,
                            obscureText: !_showPass,
                            textDirection: _dirOf(_pass.text),
                            textAlign: _dirOf(_pass.text) == TextDirection.rtl
                                ? TextAlign.right
                                : TextAlign.left,
                            keyboardType: _pinMode
                                ? TextInputType.number
                                : TextInputType.visiblePassword,
                            inputFormatters: _pinMode
                                ? [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(
                                        kMaxPinLength)
                                  ]
                                : null,
                            style: T.body,
                            cursorColor: C.primary,
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _submit(),
                            decoration: _decoration(
                              _pinMode ? 'رقم الموظف (PIN)' : 'كلمة المرور',
                              _pinMode
                                  ? Icons.pin_outlined
                                  : Icons.lock_rounded,
                              suffix: IconButton(
                                icon: Icon(
                                    _showPass
                                        ? Icons.visibility_off_rounded
                                        : Icons.visibility_rounded,
                                    size: 20,
                                    color: C.text3),
                                onPressed: () =>
                                    setState(() => _showPass = !_showPass),
                              ),
                            ),
                          ),
                          if (!_pinMode) ...[
                            const SizedBox(height: 10),
                            Row(children: [
                              Text('قوة كلمة المرور', style: T.small),
                              const Spacer(),
                              Text(strength.$2,
                                  style: T.small.copyWith(
                                      color: strength.$1 >= 3
                                          ? C.success
                                          : strength.$1 == 2
                                              ? C.warning
                                              : C.text3)),
                            ]),
                            const SizedBox(height: 6),
                            Row(children: [
                              for (var i = 0; i < 4; i++) ...[
                                Expanded(
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 220),
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: i < strength.$1
                                          ? (strength.$1 >= 3
                                              ? C.success
                                              : strength.$1 == 2
                                                  ? C.warning
                                                  : C.danger)
                                          : Colors.white.withOpacity(.14),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                ),
                                if (i < 3) const SizedBox(width: 6),
                              ],
                            ]),
                          ],
                          AnimatedSize(
                            duration: const Duration(milliseconds: 220),
                            child: _error == null
                                ? const SizedBox(width: double.infinity)
                                : Padding(
                                    padding: const EdgeInsets.only(top: 12),
                                    child: Row(children: [
                                      const Icon(Icons.error_outline_rounded,
                                          color: C.danger, size: 18),
                                      const SizedBox(width: 8),
                                      Expanded(
                                          child: Text(_error!,
                                              style: T.small
                                                  .copyWith(color: C.danger))),
                                    ]),
                                  ),
                          ),
                          const SizedBox(height: 18),
                          PHButton(
                            _lockSeconds > 0
                                ? 'مقفول — $_lockSeconds ثانية'
                                : _busy
                                    ? 'جارٍ التحقق...'
                                    : 'تسجيل الدخول',
                            big: true,
                            expand: true,
                            onTap: (_busy || _lockSeconds > 0) ? null : _submit,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 6,
                            children: [
                              if (!_pinMode)
                                PHButton('نسيت كلمة المرور؟',
                                    kind: BtnKind.ghost,
                                    onTap: _busy ? null : _forgotPassword),
                              PHButton(
                                  _pinMode
                                      ? 'الدخول بكلمة المرور'
                                      : 'دخول برقم الموظف PIN',
                                  kind: BtnKind.ghost,
                                  onTap: _busy
                                      ? null
                                      : () => setState(() {
                                            _pinMode = !_pinMode;
                                            _pass.clear();
                                            _error = null;
                                          })),
                              if (_fpAvailable)
                                PHButton('دخول بالبصمة',
                                    icon: Icons.fingerprint_rounded,
                                    kind: BtnKind.ghost,
                                    onTap: _busy ? null : _loginFingerprint),
                            ],
                          ),
                        ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
