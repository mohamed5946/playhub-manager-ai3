import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../core/app_colors.dart';
import '../core/app_constants.dart';
import '../core/widgets/app_background.dart';
import '../core/widgets/app_logo.dart';
import '../data/services/audit_service.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/force_password_change_screen.dart';
import '../features/auth/first_run_setup_screen.dart';
import '../features/auth/login_screen.dart';
import '../features/updates/update_service.dart';
import '../providers.dart';
import 'home_shell.dart';

/// يوجّه المستخدم حسب حالة الإعداد والدخول.
class AppGate extends ConsumerStatefulWidget {
  const AppGate({super.key});

  @override
  ConsumerState<AppGate> createState() => _AppGateState();
}

class _AppGateState extends ConsumerState<AppGate> {
  @override
  void initState() {
    super.initState();
    // الفاعل الحالي لسجل التدقيق — يُقرأ حيًا عند كل تسجيل،
    // فيبقى صحيحًا بعد تبديل المستخدم دون إعادة تشغيل.
    AuditService.setActorResolver(() {
      final user = ref.read(authControllerProvider).valueOrNull?.user;
      if (user == null) {
        return null;
      }
      return (id: user.id, username: user.username);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(backupServiceProvider).runAutomaticDailyBackup();
      _recordInstalledIfUpgraded();
    });
  }

  /// يسجّل «تثبيت تحديث» عند أول تشغيل لإصدار أحدث (W-21).
  /// الإصدار المثبَّت يُحفظ في app_meta — أول تشغيل يُختم بلا تدقيق.
  Future<void> _recordInstalledIfUpgraded() async {
    try {
      final database = ref.read(appDatabaseProvider).database;
      final rows = await database.query(
        'app_meta',
        columns: <String>['value'],
        where: 'key = ?',
        whereArgs: const <Object?>['installed_version'],
        limit: 1,
      );
      final previous =
          rows.isEmpty ? '' : (rows.first['value'] as String? ?? '');
      const current = AppConstants.appVersion;
      if (previous.isEmpty) {
        await database.insert(
          'app_meta',
          <String, Object?>{'key': 'installed_version', 'value': current},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        return;
      }
      if (previous == current) {
        return;
      }
      await UpdateService(
        audit: ref.read(auditServiceProvider),
        diagnostics: ref.read(diagnosticsServiceProvider),
      ).recordInstalledIfUpgraded(
        previousVersion: previous,
        currentVersion: current,
      );
      await database.update(
        'app_meta',
        <String, Object?>{'value': current},
        where: 'key = ?',
        whereArgs: const <Object?>['installed_version'],
      );
    } catch (_) {
      // التدقيق أفضل جهد — لا يوقف التشغيل أبدًا.
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);

    return auth.when(
      loading: () => const _Splash(),
      error: (error, stack) => _FatalError(error: error.toString()),
      data: (state) {
        if (state.setupRequired) {
          return const FirstRunSetupScreen();
        }
        if (state.passwordChangeRequired) {
          return const ForcePasswordChangeScreen();
        }
        if (state.isAuthenticated) {
          return const HomeShell();
        }
        return const LoginScreen();
      },
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: AppBackground(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppLogo(size: 72),
              SizedBox(height: 22),
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FatalError extends StatelessWidget {
  const _FatalError({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.error_outline,
                  size: 42,
                  color: AppColors.danger,
                ),
                const SizedBox(height: 14),
                const Text(
                  'تعذّر تشغيل البرنامج',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
