import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/gamepad_painter.dart';
import '../../core/widgets/gradient_button.dart';
import '../../providers.dart';
import 'auth_controller.dart';

/// صفحة الدخول — تصميم لوحة التصميم المعتمدة:
/// يسار: شعار PlayHub + يد تحكم طافية على منصة مضيئة + 3 مزايا.
/// يمين: بطاقة الدخول (اسم مستخدم، كلمة مرور، دخول، نسيت كلمة
/// المرور؟، تذكرني checkbox، دخول برقم الموظف PIN).
/// أسفل: شريط بالإصدار والتاريخ والوقت الحي.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _usernameController = TextEditingController();
  final _secretController = TextEditingController();
  final _passwordFocus = FocusNode();
  final _submitFocus = FocusNode();
  bool _rememberMe = false;
  bool _obscureSecret = true;
  bool _pinMode = false;

  @override
  void initState() {
    super.initState();
    _loadRememberedUsername();
  }

  Future<void> _loadRememberedUsername() async {
    final saved =
        await ref.read(settingsRepositoryProvider).read('last_username');
    if (!mounted) {
      return;
    }
    if (saved.isNotEmpty) {
      _usernameController.text = saved;
      setState(() => _rememberMe = true);
    }
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _secretController.dispose();
    _passwordFocus.dispose();
    _submitFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _usernameController.text.trim();
    final secret = _secretController.text;
    if (username.isEmpty || secret.isEmpty) {
      return;
    }
    if (_pinMode &&
        (secret.length < AppConstants.minPinLength ||
            secret.length > AppConstants.maxPinLength)) {
      return;
    }
    final result = _pinMode
        ? await ref
            .read(authControllerProvider.notifier)
            .signInWithPin(username, secret)
        : await ref
            .read(authControllerProvider.notifier)
            .signIn(username, secret);
    if (!mounted) {
      return;
    }
    if (result.success) {
      final settings = ref.read(settingsRepositoryProvider);
      if (_rememberMe) {
        await settings.write('last_username', username);
      } else {
        await settings.write('last_username', '');
      }
    }
  }

  void _showForgotPassword() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('نسيت كلمة المرور؟'),
        content: const Text(
          'كلمات المرور لا تُسترجع من داخل البرنامج.\n\n'
          'اطلب من المالك إعادة تعيين كلمة مرورك من الإعدادات ← الموظفون، '
          'أو من صفحة الإعداد الأولي إذا كان هذا حساب الأدمن.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('فهمت'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider).valueOrNull;
    final busy = authState?.busy ?? false;
    final errorMessage = authState?.error;
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;

    return Scaffold(
      body: Column(
        children: <Widget>[
          Expanded(
            child: wide
                ? _wideLayout(busy, errorMessage)
                : _narrowLayout(busy, errorMessage),
          ),
          _BottomBar(),
        ],
      ),
    );
  }

  Widget _wideLayout(bool busy, String? errorMessage) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(flex: 5, child: _BrandPanel()),
        Expanded(
          flex: 4,
          child: Center(
            child: SingleChildScrollView(
              padding:
                  const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: _loginCard(busy, errorMessage),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _narrowLayout(bool busy, String? errorMessage) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: <Widget>[
          const _BrandHeaderCompact(),
          const SizedBox(height: 8),
          const SizedBox(
            width: 260,
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: <Widget>[
                Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: GlowPlatform(width: 260, height: 56),
                ),
                FloatingWidget(
                  amplitude: 8,
                  child: CustomPaint(
                    size: Size(240, 150),
                    painter: GamepadPainter(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: _loginCard(busy, errorMessage),
          ),
        ],
      ),
    );
  }

  Widget _loginCard(bool busy, String? errorMessage) {
    return _LoginCard(
      usernameController: _usernameController,
      secretController: _secretController,
      passwordFocus: _passwordFocus,
      submitFocus: _submitFocus,
      rememberMe: _rememberMe,
      onRememberMeChanged: (value) =>
          setState(() => _rememberMe = value ?? false),
      obscureSecret: _obscureSecret,
      onToggleObscure: () => setState(() => _obscureSecret = !_obscureSecret),
      pinMode: _pinMode,
      onTogglePinMode: () {
        setState(() {
          _pinMode = !_pinMode;
          _secretController.clear();
          _obscureSecret = true;
        });
      },
      onForgotPassword: _showForgotPassword,
      onSubmit: _submit,
      busy: busy,
      errorMessage: errorMessage,
    );
  }
}

/// اللوحة اليسرى في العرض الواسع — الشعار + اليد الطافية + المزايا.
class _BrandPanel extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: <Color>[
            Color(0xFF0B1220),
            Color(0xFF12203D),
            Color(0xFF0E1B33),
          ],
        ),
      ),
      child: Stack(
        children: <Widget>[
          // دوائر زخرفية خافتة — إحساس صالة ألعاب.
          Positioned(
            top: -70,
            left: -70,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary.withOpacity(0.18),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            right: -60,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.accent.withOpacity(0.14),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(36, 40, 36, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    AppLogo(size: 52),
                    SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'PlayHub',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          'MANAGER',
                          style: TextStyle(
                            color: AppColors.accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 4,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: 10),
                Text(
                  'إدارة صالة الألعاب — كل الأقسام في مكان واحد',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Spacer(),
                Center(
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: <Widget>[
                      Padding(
                        padding: EdgeInsets.only(bottom: 4),
                        child: GlowPlatform(width: 360, height: 96),
                      ),
                      FloatingWidget(
                        amplitude: 12,
                        child: CustomPaint(
                          size: Size(330, 205),
                          painter: GamepadPainter(),
                        ),
                      ),
                    ],
                  ),
                ),
                Spacer(),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    _FeatureChip(
                      icon: Icons.bar_chart_outlined,
                      label: 'تقارير وتحليلات متقدمة',
                    ),
                    _FeatureChip(
                      icon: Icons.emoji_events_outlined,
                      label: 'بطولات وتحديات',
                    ),
                    _FeatureChip(
                      icon: Icons.dashboard_customize_outlined,
                      label: 'إدارة متكاملة لكل أقسام المحل',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandHeaderCompact extends StatelessWidget {
  const _BrandHeaderCompact();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        AppLogo(size: 44),
        SizedBox(width: 10),
        Text(
          'PlayHub Manager',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 15, color: AppColors.accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة الدخول — نفسها في العرض الواسع والضيق.
class _LoginCard extends StatelessWidget {
  const _LoginCard({
    required this.usernameController,
    required this.secretController,
    required this.passwordFocus,
    required this.submitFocus,
    required this.rememberMe,
    required this.onRememberMeChanged,
    required this.obscureSecret,
    required this.onToggleObscure,
    required this.pinMode,
    required this.onTogglePinMode,
    required this.onForgotPassword,
    required this.onSubmit,
    required this.busy,
    required this.errorMessage,
  });

  final TextEditingController usernameController;
  final TextEditingController secretController;
  final FocusNode passwordFocus;
  final FocusNode submitFocus;
  final bool rememberMe;
  final ValueChanged<bool?> onRememberMeChanged;
  final bool obscureSecret;
  final VoidCallback onToggleObscure;
  final bool pinMode;
  final VoidCallback onTogglePinMode;
  final VoidCallback onForgotPassword;
  final Future<void> Function() onSubmit;
  final bool busy;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              pinMode ? 'دخول برقم الموظف' : 'تسجيل الدخول',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              pinMode
                  ? 'أدخل اسم المستخدم ورقم الموظف (PIN) المكوّن من 4 إلى 6 أرقام'
                  : 'أهلًا بعودتك — أدخل بياناتك للمتابعة',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: usernameController,
              enabled: !busy,
              autofocus: true,
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => passwordFocus.requestFocus(),
              decoration: const InputDecoration(
                labelText: 'اسم المستخدم',
                prefixIcon: Icon(Icons.person_outline),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: secretController,
              focusNode: passwordFocus,
              enabled: !busy,
              obscureText: obscureSecret,
              keyboardType:
                  pinMode ? TextInputType.number : TextInputType.visiblePassword,
              inputFormatters: pinMode
                  ? <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(
                        AppConstants.maxPinLength,
                      ),
                    ]
                  : null,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmit(),
              decoration: InputDecoration(
                labelText: pinMode ? 'رقم الموظف (PIN)' : 'كلمة المرور',
                prefixIcon: Icon(
                  pinMode ? Icons.pin_outlined : Icons.lock_outline,
                ),
                suffixIcon: IconButton(
                  tooltip: obscureSecret ? 'إظهار' : 'إخفاء',
                  onPressed: onToggleObscure,
                  icon: Icon(
                    obscureSecret
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            if (errorMessage != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.danger.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  errorMessage!,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Checkbox(
                  value: rememberMe,
                  onChanged: busy ? null : onRememberMeChanged,
                ),
                Flexible(
                  child: GestureDetector(
                    onTap:
                        busy ? null : () => onRememberMeChanged(!rememberMe),
                    child: const Text(
                      'تذكرني',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                if (!pinMode)
                  TextButton(
                    onPressed: busy ? null : onForgotPassword,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('نسيت كلمة المرور؟'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Focus(
              focusNode: submitFocus,
              child: GradientButton(
                onPressed: busy ? null : onSubmit,
                isLoading: busy,
                icon: Icons.login,
                child: Text(pinMode ? 'دخول بالـ PIN' : 'دخول'),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: busy ? null : onTogglePinMode,
              icon: Icon(
                pinMode ? Icons.lock_outline : Icons.pin_outlined,
                size: 18,
              ),
              label: Text(
                pinMode ? 'الدخول بكلمة المرور' : 'دخول برقم الموظف PIN',
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 46),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// شريط سفلي: الإصدار + التاريخ والوقت الحي — أرقام غربية دائمًا.
class _BottomBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.outline)),
      ),
      child: Row(
        children: <Widget>[
          const Text(
            'الإصدار ${AppConstants.appVersion}',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          StreamBuilder<DateTime>(
            stream: Stream<DateTime>.periodic(
              const Duration(seconds: 1),
              (_) => DateTime.now(),
            ),
            initialData: DateTime.now(),
            builder: (context, snapshot) {
              final now = snapshot.data ?? DateTime.now();
              return Text(
                _formatArabicDateTime(now),
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  static String _formatArabicDateTime(DateTime now) {
    const days = <String>[
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    const months = <String>[
      'يناير',
      'فبراير',
      'مارس',
      'أبريل',
      'مايو',
      'يونيو',
      'يوليو',
      'أغسطس',
      'سبتمبر',
      'أكتوبر',
      'نوفمبر',
      'ديسمبر',
    ];
    final dayName = days[now.weekday - 1];
    final monthName = months[now.month - 1];
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    return '$dayName ${now.day} $monthName ${now.year} — $hh:$mm:$ss';
  }
}
