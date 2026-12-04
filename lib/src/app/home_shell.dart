import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/money.dart';
import '../core/widgets/app_toast.dart';
import '../core/widgets/blurred_dialog.dart';
import '../features/about/about_screen.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/first_login_password_dialog.dart';
import '../features/customers/customers_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/devtools/dev_invite_gate_dialog.dart';
import '../features/devtools/dev_tools_screen.dart';
import '../features/invoices/invoices_screen.dart';
import '../features/navigation/nav_destinations.dart';
import '../features/navigation/side_nav_bar.dart';
import '../features/partitions/live_sessions_controller.dart';
import '../features/partitions/partitions_screen.dart';
import '../features/products/products_screen.dart';
import '../features/records/records_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/sessions/sessions_screen.dart';
import '../features/settings/settings_providers.dart';
import '../features/settings/settings_screen.dart';
import '../features/tournaments/tournaments_screen.dart';
import 'top_bar.dart';

/// الهيكل الرئيسي — قايمة جانبية يمنى وشاشات معلّقة.
///
/// في اتجاه RTL يأتي أول عنصر في الـ Row على اليمين، فالقايمة
/// الجانبية أول عنصر فتظهر على اليمين دائمًا.
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  /// نافذة تغيير كلمة المرور عند أول دخول ظهرت مرة في هذا الدخول.
  bool _firstLoginDialogShown = false;

  /// الجلسات التي أُطلق تنبيه تجاوز وقتها في هذا الدخول — مرة واحدة
  /// لكل جلسة، حتى لو بقيت في الوقت الإضافي ساعات.
  final Set<int> _overtimeToasted = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowFirstLoginDialog());
  }

  /// يعرض نافذة تغيير كلمة المرور مرة واحدة لكل دخول، فوق الهيكل
  /// العادي، ولا يمكن إغلاقها قبل الحفظ.
  Future<void> _maybeShowFirstLoginDialog() async {
    if (_firstLoginDialogShown || !mounted) {
      return;
    }
    final auth = ref.read(authControllerProvider).valueOrNull;
    if (auth == null || !auth.passwordChangeRequired) {
      return;
    }
    _firstLoginDialogShown = true;
    await showBlurredDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const FirstLoginPasswordDialog(),
    );
  }

  Future<void> _select(int index) async {
    // أدوات المطور: النقر يفتح بوابة كود الدعوة أولًا — النجاح
    // فقط هو ما ينقل للشاشة، والفتح للجلسة الحالية فقط.
    final destinations = _visibleDestinations();
    final clamped = index.clamp(0, destinations.length - 1);
    if (destinations[clamped].id == 'devtools' && index != _index) {
      final unlocked =
          ref.read(authControllerProvider).valueOrNull?.devToolsUnlocked ??
              false;
      if (!unlocked) {
        final opened = await showBlurredDialog<bool>(
          context: context,
          builder: (_) => const DevInviteGateDialog(),
        );
        if (opened != true || !mounted) {
          return;
        }
      }
    }
    if (index != _index) {
      // الإعدادات تُقفل تلقائيًا عند الخروج منها.
      ref.read(authControllerProvider.notifier).lockSettings();
    }
    setState(() => _index = index);
  }

  void _openUpdates() {
    // يُقرأ هنا بـ read لأن هذه دالة رد فعل (callback) لا build.
    final user = ref.read(authControllerProvider).valueOrNull?.user;
    final isOwner = user?.role.canManageSettings ?? false;
    final destinations = navDestinations
        .where((item) => !item.ownerOnly || isOwner)
        .toList();
    final settingsIndex =
        destinations.indexWhere((item) => item.id == 'settings');
    if (settingsIndex < 0) {
      return;
    }
    ref.read(settingsTabProvider.notifier).state =
        SettingsScreen.updatesTabIndex;
    _select(settingsIndex);
  }

  List<NavDestination> _visibleDestinations() {
    final user = ref.watch(authControllerProvider).valueOrNull?.user;
    final isOwner = user?.role.canManageSettings ?? false;
    return navDestinations
        .where((item) => !item.ownerOnly || isOwner)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    // تنبيه الوقت الإضافي — مرة واحدة لكل جلسة في هذا الدخول، لحظة
    // تجاوزها وقتها المحجوز (أو لحظة رؤيتها متجاوزة عند فتح البرنامج).
    ref.listen(liveSessionsProvider, (_, next) {
      final items = next.valueOrNull;
      if (items == null) {
        return;
      }
      for (final item in items) {
        final session = item.session;
        if (session == null || !item.isOvertime) {
          continue;
        }
        if (!_overtimeToasted.add(session.id)) {
          continue;
        }
        final message =
            'تجاوزت جلسة ${item.partition.name} الوقت المحدد (+${item.overtimeMinutes} دقيقة) — زيادة ${Money.format(item.overtimeAmount)} حتى الآن.';
        WidgetsBinding.instance.addPostFrameCallback(
          (_) {
            if (mounted) {
              showToast(context, message, type: AppToastType.warning);
            }
          },
        );
      }
    });

    final destinations = _visibleDestinations();
    final index = _index.clamp(0, destinations.length - 1);
    // إعادة تعيين كلمة مرور المالك أثناء الجلسة تُظهر النافذة
    // عند أول تحديث للحالة بعدها.
    final passwordChangeRequired = ref
            .watch(authControllerProvider)
            .valueOrNull
            ?.passwordChangeRequired ??
        false;
    if (passwordChangeRequired && !_firstLoginDialogShown) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _maybeShowFirstLoginDialog());
    }

    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SideNavBar(
            destinations: destinations,
            currentIndex: index,
            onSelect: _select,
            onOpenUpdates: _openUpdates,
          ),
          Expanded(
            child: Column(
              children: <Widget>[
                const TopBar(),
                Expanded(
                  child: IndexedStack(
                    index: index,
                    children: <Widget>[
                      for (final destination in destinations)
                        _screenFor(destination.id),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _screenFor(String id) {
    switch (id) {
      case 'dashboard':
        return DashboardScreen(
          onShowDevices: () {
            // رد فعل من زر — يُقرأ بـ read لا watch.
            final currentUser =
                ref.read(authControllerProvider).valueOrNull?.user;
            final isOwner = currentUser?.role.canManageSettings ?? false;
            final visible = navDestinations
                .where((item) => !item.ownerOnly || isOwner)
                .toList();
            final partitionsIndex =
                visible.indexWhere((item) => item.id == 'partitions');
            if (partitionsIndex >= 0) {
              _select(partitionsIndex);
            }
          },
        );
      case 'partitions':
        return const PartitionsScreen();
      case 'sessions':
        return const SessionsScreen();
      case 'invoices':
        return const InvoicesScreen();
      case 'products':
        return const ProductsScreen();
      case 'tournaments':
        return const TournamentsScreen();
      case 'reports':
        return const ReportsScreen();
      case 'records':
        return const RecordsScreen();
      case 'settings':
        return const SettingsScreen();
      case 'about':
        return const AboutScreen();
      case 'devtools':
        return const DevToolsScreen();
      case 'customers':
        return const CustomersScreen();
      default:
        return const DashboardScreen();
    }
  }
}
