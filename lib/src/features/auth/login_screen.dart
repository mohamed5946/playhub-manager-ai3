import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/gradient_button.dart';
import '../../providers.dart';
import 'auth_controller.dart';

/// صفحة الدخول — خلفية واحدة متصلة (full-bleed):
/// مشهد مقهى الألعاب (الدراع على المنصة المضيئة، login_bg_wide.jpg)
/// يمتد على الصفحة كلها، وبطاقة الدخول شريحة زجاجية (frosted glass)
/// تطفو فوقه يمينًا — لا شاشة مقسومة لنصفين.
/// أسفل: شريط بالإصدار والتاريخ والوقت الحي. بطاقة الدخول: اسم مستخدم،
/// كلمة مرور، دخول، نسيت كلمة المرور، تذكرني checkbox، دخول برقم الموظف.
/// ملحوظة RTL: أول عنصر في الـ Row يظهر يمينًا.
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

  // إجراء استعادة كلمة مرور المالك (W-25) — موثّق هنا لأنه لا يوجد
  // استرجاع من داخل البرنامج عن قصد (أي زر استرجاع داخل البرنامج
  // سيكون ثغرة: أي شخص يصل للجهاز يستطيع تجاوز كلمة مرور المالك).
  //
  // 1. حساب موظف: المالك يعيد تعيين كلمة المرور من الإعدادات ← الموظفون.
  // 2. حساب المالك نفسه: تُستعاد نسخة احتياطية من قبل آخر تغيير لكلمة
  //    المرور — النسخة تحمل كلمة المرور القديمة، فيدخل بها المالك ثم
  //    يغيّرها فورًا (الاستعادة مسجّلة في سجل التدقيق).
  // 3. لو لا توجد نسخة: الحل الوحيد إعادة ضبط البرنامج (حذف قاعدة
  //    البيانات وإعادة الإعداد الأولي) — كل السجلات تُفقد. لهذا تطلب
  //    صفحة الإعداد الأولي من المالك الاحتفاظ بكلمة المرور في مكان آمن.
  void _showForgotPassword() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('نسيت كلمة المرور؟'),
        content: const Text(
          'كلمات المرور لا تُسترجع من داخل البرنامج.\n\n'
          'لو حسابك حساب موظف: اطلب من المالك إعادة تعيين كلمة مرورك '
          'من الإعدادات ← الموظفون.\n\n'
          'لو نسيت كلمة مرور المالك نفسه: استعد نسخة احتياطية من قبل '
          'آخر تغيير لكلمة المرور (النسخة تحمل كلمة المرور القديمة). '
          'ولو لا توجد نسخة، الحل الوحيد إعادة ضبط البرنامج من جديد '
          'وفقدان كل السجلات.',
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
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                // الخلفية: مشهد واحد متصل على الصفحة كلها.
                const _FloatingBackground(),
                // تدرّج خفيف لقراءة البطاقة — اليمين أغمق قليلًا حيث
                // البطاقة، واليسار أغمق حيث عمق المشهد.
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: <Color>[
                        Color(0x33050A14),
                        Color(0x00050A14),
                        Color(0x40050A14),
                      ],
                      stops: <double>[0.0, 0.55, 1.0],
                    ),
                  ),
                ),
                if (wide)
                  _wideLayout(busy, errorMessage)
                else
                  _narrowLayout(busy, errorMessage),
              ],
            ),
          ),
          const _BottomBar(),
        ],
      ),
    );
  }

  /// العرض الواسع: البطاقة تطفو يمينًا (أول عنصر في الـ Row في RTL)،
  /// وباقي الصفحة مشهد مفتوح.
  Widget _wideLayout(bool busy, String? errorMessage) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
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
        const Expanded(flex: 5, child: SizedBox.shrink()),
      ],
    );
  }

  /// العرض الضيق: البطاقة متمركزة فوق المشهد.
  Widget _narrowLayout(bool busy, String? errorMessage) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: _loginCard(busy, errorMessage),
        ),
      ),
    );
  }

  /// البطاقة شريحة زجاجية تطفو فوق الخلفية: ضبابية + شفافية + ظل.
  Widget _loginCard(bool busy, String? errorMessage) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: _LoginCard(
          usernameController: _usernameController,
          secretController: _secretController,
          passwordFocus: _passwordFocus,
          submitFocus: _submitFocus,
          rememberMe: _rememberMe,
          onRememberMeChanged: (value) =>
              setState(() => _rememberMe = value ?? false),
          obscureSecret: _obscureSecret,
          onToggleObscure: () =>
              setState(() => _obscureSecret = !_obscureSecret),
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
        ),
      ),
    );
  }
}

/// خلفية الدخول — مشهد واحد متصل (login_bg_wide.jpg، 1920×1080)
/// يغطي الصفحة كلها مع حركة طفو بطيئة وناعمة بلا أي تقطيع:
/// إزاحة رأسية جيبية ±7 بكسل مع تكبير 1.07 حتى لا تظهر حواف الصورة أبدًا.
/// المحاذاة للأسفل حتى تبقى شرائط الصورة السفلية ظاهرة دائمًا (لا قصّ).
class _FloatingBackground extends StatefulWidget {
  const _FloatingBackground();

  @override
  State<_FloatingBackground> createState() => _FloatingBackgroundState();
}

class _FloatingBackgroundState extends State<_FloatingBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/images/login_bg_wide.jpg',
      fit: BoxFit.cover,
      alignment: Alignment.bottomCenter,
      width: double.infinity,
      height: double.infinity,
    );
    final floating = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final angle = _controller.value * 2 * math.pi;
        return Transform.translate(
          offset: Offset(0, 7 * math.sin(angle)),
          child: Transform.scale(scale: 1.07, child: child),
        );
      },
      child: image,
    );
    return ClipRect(child: floating);
  }
}

/// بطاقة الدخول — مثل الصورة المرجعية: حدود زرقاء متوهجة، أيقونة يد تحكم،
/// عنوان ترحيب، ثم الحقول وزر الدخول وفاصل «أو» وزر الـ PIN.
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
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface.withOpacity(0.78),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.28)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withOpacity(0.35),
            blurRadius: 32,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: AppColors.primary.withOpacity(0.18),
            blurRadius: 26,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: AppColors.primaryGradient,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.sports_esports,
                    size: 26,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'مرحباً بك في',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'PlayHub Manager',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        'سجل دخولك للمتابعة',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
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
            const SizedBox(height: 12),
            const Row(
              children: <Widget>[
                Expanded(child: Divider(color: AppColors.outline)),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'أو',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(child: Divider(color: AppColors.outline)),
              ],
            ),
            const SizedBox(height: 12),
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

/// شريط سفلي — مثل الصورة المرجعية: التاريخ والوقت الحي يمينًا،
/// «معاً .. ننجح أكثر» في المنتصف، والإصدار يسارًا.
/// أرقام غربية دائمًا.
class _BottomBar extends StatelessWidget {
  const _BottomBar();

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
          const Expanded(
            child: Text(
              'معاً .. ننجح أكثر',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const Icon(
            Icons.emoji_events_outlined,
            size: 14,
            color: AppColors.warning,
          ),
          const SizedBox(width: 6),
          const Text(
            'PlayHub Manager ${AppConstants.appVersion}',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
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
