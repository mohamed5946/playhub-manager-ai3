import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme.dart';
import 'data/settings.dart';
import 'features/auth/change_password_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/setup_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/splash/splash_screen.dart';
import 'providers.dart';

/// هل اكتمل الإعداد الأول؟
final setupDoneProvider = StateProvider<bool>((ref) => Settings.setupDone);

class PlayHubApp extends ConsumerWidget {
  const PlayHubApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(auditUserSyncProvider);
    return MaterialApp(
      title: kAppTitle,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ar', 'EG'),
      supportedLocales: const [Locale('ar', 'EG'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const Gate(),
    );
  }
}

/// بوابة الدخول: إعداد أول ← تسجيل دخول ← تغيير إجباري ← النظام.
class Gate extends ConsumerStatefulWidget {
  const Gate({super.key});
  @override
  ConsumerState<Gate> createState() => _GateState();
}

class _GateState extends ConsumerState<Gate> {
  bool _splashDone = false;

  @override
  Widget build(BuildContext context) {
    if (!_splashDone) {
      return SplashScreen(onDone: () {
        if (mounted) setState(() => _splashDone = true);
      });
    }
    final setupDone = ref.watch(setupDoneProvider);
    final user = ref.watch(currentUserProvider);

    final Widget page;
    final String key;
    if (!setupDone) {
      page = const SetupScreen();
      key = 'setup';
    } else if (user == null) {
      page = const LoginScreen();
      key = 'login';
    } else if (user.mustChange) {
      page = const ChangePasswordScreen();
      key = 'change';
    } else {
      page = const AppShell();
      key = 'shell';
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 520),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (c, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .985, end: 1.0).animate(a), child: c),
      ),
      child: KeyedSubtree(key: ValueKey(key), child: page),
    );
  }
}
