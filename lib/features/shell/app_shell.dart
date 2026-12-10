import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/avatars.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/shift_repo.dart';
import '../../services/backup_service.dart';
import '../about/about_screen.dart';
import '../backup/backup_screen.dart';
import '../cashbox/cashbox_screen.dart';
import '../cashbox/shifts_screen.dart';
import '../customer_display/customer_display_screen.dart';
import '../customers/customers_screen.dart';
import '../customers/loyalty_screen.dart';
import '../customers/packages_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../inventory/inventory_screen.dart';
import '../invoices/invoices_screen.dart';
import '../maintenance/maintenance_screen.dart';
import '../reports/insights_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';
import '../stations/stations_screen.dart';
import '../tournaments/tournaments_screen.dart';
import '../updates/updates_screen.dart';
import 'admin_gate.dart';
import 'admin_profile.dart';
import 'alerts.dart';

/// الصفحة الحالية في الشاشة الرئيسية
final pageProvider = StateProvider<String>((ref) => 'dashboard');

class NavItem {
  final String id;
  final String label;
  final IconData icon;
  final bool Function(String role) visible;
  final Widget Function() build;
  const NavItem(this.id, this.label, this.icon, this.visible, this.build);
}

bool _all(String r) => true;

final List<(String, List<NavItem>)> kNav = [
  ('التشغيل', [
    NavItem('dashboard', 'لوحة التحكم', Icons.space_dashboard_rounded, _all, () => const DashboardScreen()),
    NavItem('stations', 'الأجهزة', Icons.sports_esports_rounded, _all, () => const StationsScreen()),
    NavItem('invoices', 'الفواتير', Icons.receipt_long_rounded, _all, () => const InvoicesScreen()),
  ]),
  ('المالية', [
    NavItem('cashbox', 'الخزنة', Icons.account_balance_wallet_rounded, _all, () => const CashboxScreen()),
    NavItem('shifts', 'الورديات', Icons.schedule_rounded, _all, () => const ShiftsScreen()),
    NavItem('reports', 'التقارير', Icons.assessment_rounded, Perm.viewReports, () => const ReportsScreen()),
    NavItem('insights', 'تحليلات الأعمال', Icons.insights_rounded, Perm.viewReports, () => const InsightsScreen()),
  ]),
  ('العملاء', [
    NavItem('customers', 'العملاء', Icons.groups_rounded, _all, () => const CustomersScreen()),
    NavItem('packages', 'الباقات والرصيد', Icons.card_giftcard_rounded, _all, () => const PackagesScreen()),
    NavItem('loyalty', 'الولاء والمكافآت', Icons.workspace_premium_rounded, _all, () => const LoyaltyScreen()),
    NavItem('tournaments', 'البطولات', Icons.emoji_events_rounded, _all, () => const TournamentsScreen()),
  ]),
  ('الإدارة', [
    NavItem('inventory', 'المنتجات والمخزون', Icons.inventory_2_rounded, _all, () => const InventoryScreen()),
    NavItem('maintenance', 'الصيانة', Icons.build_circle_rounded, _all, () => const MaintenanceScreen()),
  ]),
  ('النظام', [
    NavItem('backup', 'النسخ الاحتياطي', Icons.cloud_sync_rounded, Perm.backup, () => const BackupScreen()),
    NavItem('display', 'شاشة العميل', Icons.connected_tv_rounded, _all, () => const CustomerDisplayScreen()),
    NavItem('updates', 'التحديثات', Icons.system_update_rounded, _all, () => const UpdatesScreen()),
    NavItem('about', 'عن التطبيق', Icons.info_rounded, _all, () => const AboutScreen()),
    NavItem('settings', 'الإعدادات', Icons.tune_rounded, Perm.openSettings, () => const SettingsScreen()),
  ]),
];

Iterable<NavItem> get _flat => kNav.expand((g) => g.$2);

/// التنقل مع بوابة الإعدادات
Future<void> navigate(BuildContext context, WidgetRef ref, String id) async {
  final role = ref.read(currentUserProvider)?.role ?? Role.cashier;
  if (id == 'settings') {
    if (!Perm.openSettings(role)) {
      await Audit.log('محاولة وصول مرفوضة للإعدادات', entity: 'settings');
      if (context.mounted) toast(context, 'الإعدادات للأدمن فقط', error: true);
      return;
    }
    if (!ref.read(settingsUnlockedProvider)) {
      final ok = await askAdminPassword(context, ref);
      if (!ok) return;
    }
  }
  ref.read(pageProvider.notifier).state = id;
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});
  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  Timer? _watch;
  DateTime _lastActive = DateTime.now();
  final Set<String> _sounded = {};

  @override
  void initState() {
    super.initState();
    // الضغط على الـ toast يفتح نافذة التنبيهات.
    onIslandToastTap = (ctx) => showNotificationsDialog(ctx);
    HardwareKeyboard.instance.addHandler(_onKey);
    _watch = Timer.periodic(const Duration(seconds: 20), (_) => _idleCheck());
    // نسخة احتياطية يومية تلقائية بعد تشغيل الواجهة
    Future.delayed(const Duration(seconds: 4), () async {
      await BackupService.autoIfDue();
      if (mounted) bump(ref);
    });
    // فتح وردية تلقائيًا عند تشغيل البرنامج (خيار الأدمن في الإعدادات ← المحل).
    Future.delayed(const Duration(seconds: 2), () async {
      if (!Settings.getB('auto_open_shift')) return;
      final u = ref.read(currentUserProvider);
      if (u == null) return;
      try {
        final existing = await ShiftRepo.openShiftFor(u.id);
        if (existing == null) {
          await ShiftRepo.open(u.id, 0);
          if (mounted) bump(ref);
        }
      } catch (e) {
        Diag.warn('shift', 'auto-open: $e');
      }
    });
  }

  bool _onKey(KeyEvent e) {
    _lastActive = DateTime.now();
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _watch?.cancel();
    super.dispose();
  }

  void _idleCheck() {
    final idle = DateTime.now().difference(_lastActive);
    final mins = Settings.getI('autolock_minutes');
    // قفل الإعدادات بعد الخمول
    if (mins > 0 && ref.read(settingsUnlockedProvider) && idle.inMinutes >= mins) {
      ref.read(settingsUnlockedProvider.notifier).state = false;
      if (ref.read(pageProvider) == 'settings') ref.read(pageProvider.notifier).state = 'dashboard';
      Audit.log('قفل تلقائي للإعدادات', entity: 'settings');
    }
    // قفل التطبيق (العودة لشاشة الدخول). الجلسات تستمر لأنها محفوظة بتوقيتات فعلية.
    final lock = Settings.getI('applock_minutes');
    if (lock > 0 && idle.inMinutes >= lock) {
      Audit.log('قفل تلقائي للتطبيق');
      ref.read(settingsUnlockedProvider.notifier).state = false;
      ref.read(pageProvider.notifier).state = 'dashboard';
      ref.read(currentUserProvider.notifier).state = null;
    }
  }

  Future<void> _logout() async {
    await Audit.log('تسجيل خروج');
    ref.read(settingsUnlockedProvider.notifier).state = false;
    ref.read(pageProvider.notifier).state = 'dashboard';
    ref.read(currentUserProvider.notifier).state = null;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider)!;
    final page = ref.watch(pageProvider);
    // إعادة رسم الواجهة عند تغيير الإعدادات المرئية (مثل خلفية البرنامج).
    ref.watch(revisionProvider);

    // قفل الإعدادات عند الخروج منها
    ref.listen<String>(pageProvider, (prev, next) {
      if (prev == 'settings' && next != 'settings') {
        ref.read(settingsUnlockedProvider.notifier).state = false;
      }
    });
    // صوت تنبيه مرة واحدة لكل جلسة انتهى وقتها
    ref.listen<List<AlertItem>>(alertsProvider, (prev, next) {
      for (final a in next) {
        if (a.urgentSound && _sounded.add(a.id)) SystemSound.play(SystemSoundType.alert);
      }
    });

    final item = _flat.firstWhere((n) => n.id == page, orElse: () => _flat.first);
    final allowed = item.visible(user.role);
    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.f1): () => navigate(context, ref, 'dashboard'),
      const SingleActivator(LogicalKeyboardKey.f2): () => navigate(context, ref, 'stations'),
      const SingleActivator(LogicalKeyboardKey.f4): () => navigate(context, ref, 'invoices'),
      const SingleActivator(LogicalKeyboardKey.f6): () => navigate(context, ref, 'cashbox'),
      const SingleActivator(LogicalKeyboardKey.f7): () => navigate(context, ref, 'customers'),
    };

    return CallbackShortcuts(
      bindings: shortcuts,
      child: Focus(
        autofocus: true,
        child: Listener(
          onPointerDown: (_) => _lastActive = DateTime.now(),
          onPointerMove: (_) => _lastActive = DateTime.now(),
          onPointerSignal: (_) => _lastActive = DateTime.now(),
          child: Scaffold(
            body: AuroraBackground(
              backgroundImage: appBackgroundImage(),
              dim: (Settings.getD('app_bg_dim') / 100).clamp(0.0, .9),
              child: Row(children: [
                _Sidebar(user: user, current: page, onLogout: _logout),
                Expanded(
                  child: Column(children: [
                    const _TopBar(),
                    Expanded(
                      child: ScreenSwitcher(
                        screenKey: page,
                        child: allowed
                            ? item.build()
                            : const EmptyState(icon: Icons.lock_rounded, title: 'غير مصرّح', hint: 'هذه الشاشة ليست ضمن صلاحيات حسابك'),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends ConsumerWidget {
  final dynamic user;
  final String current;
  final VoidCallback onLogout;
  const _Sidebar({required this.user, required this.current, required this.onLogout});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = Settings.get('shop_name');
    return Container(
      width: 268,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
          const Color(0xFF0A1330).withOpacity(.92),
          const Color(0xFF060B1C).withOpacity(.96),
        ]),
        border: const Border(left: BorderSide(color: C.line)),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 26, 20, 18),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                boxShadow: [BoxShadow(color: C.cyan.withOpacity(.4), blurRadius: 20, spreadRadius: -4)],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Image.asset('assets/icon/playhub_icon.png', width: 46, height: 46, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(shop, style: T.h3, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text('PlayHub Manager', style: T.tiny.copyWith(color: C.cyan)),
              ]),
            ),
          ]),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            children: [
              for (final g in kNav)
                if (g.$2.any((n) => n.visible(user.role))) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                    child: Text(g.$1, style: T.tiny.copyWith(letterSpacing: .6)),
                  ),
                  for (final n in g.$2)
                    if (n.visible(user.role)) _NavTile(item: n, selected: n.id == current, onTap: () => navigate(context, ref, n.id)),
                ],
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.all(14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(.05),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: C.line),
          ),
          child: Row(children: [
            Pressable(
              onTap: () => showAdminProfile(context, ref),
              builder: (_, hover) => Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: C.brand,
                  border: Border.all(color: hover ? C.cyan : Colors.transparent, width: 2),
                ),
                alignment: Alignment.center,
                child: user.avatar != null && avatarAsset(user.avatar) != null
                    ? ClipOval(child: Image.asset(avatarAsset(user.avatar)!, width: 40, height: 40, fit: BoxFit.cover))
                    : Text(
                        user.username.isEmpty ? '?' : user.username.substring(0, 1).toUpperCase(),
                        style: T.h3.copyWith(color: const Color(0xFF021226)),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.username, style: T.body.copyWith(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(Role.label(user.role), style: T.tiny),
              ]),
            ),
            IconBtn(Icons.logout_rounded, tooltip: 'تسجيل خروج', onTap: onLogout, color: C.red),
          ]),
        ),
      ]),
    );
  }
}

class _NavTile extends StatelessWidget {
  final NavItem item;
  final bool selected;
  final VoidCallback onTap;
  const _NavTile({required this.item, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Pressable(
        onTap: onTap,
        pressedScale: .975,
        builder: (_, hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            gradient: selected
                ? LinearGradient(colors: [C.cyan.withOpacity(.20), C.blue.withOpacity(.14)])
                : null,
            color: !selected && hover ? Colors.white.withOpacity(.05) : null,
            border: Border.all(color: selected ? C.cyan.withOpacity(.35) : Colors.transparent),
            boxShadow: selected ? [BoxShadow(color: C.cyan.withOpacity(.12), blurRadius: 18)] : null,
          ),
          child: Row(children: [
            Icon(item.icon, size: 22, color: selected ? C.cyan : C.text3),
            const SizedBox(width: 14),
            Expanded(
              child: Text(item.label,
                  style: T.body.copyWith(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? C.text : C.text2)),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              width: 5,
              height: selected ? 20 : 0,
              decoration: BoxDecoration(color: C.cyan, borderRadius: BorderRadius.circular(5), boxShadow: [BoxShadow(color: C.cyan.withOpacity(.7), blurRadius: 8)]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(alertsProvider);
    final shift = ref.watch(myShiftProvider).valueOrNull;
    final now = ref.watch(tickProvider).valueOrNull ?? DateTime.now().millisecondsSinceEpoch;
    final urgent = alerts.any((a) => a.color == C.red);
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 18, 36, 0),
      child: Row(children: [
        // بطاقة التاريخ والساعة — نفس شكل وخامة كارت الأسعار في نافذة بدء
        // الجلسة بالضبط (v1.3.2): نفس اللون والتدرج والحدود والزوايا،
        // والمحتوى تاريخ + ساعة بدل الأسعار. الخط واضح وثقيل ليُقرأ بسهولة.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: C.cyan.withOpacity(.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: C.cyan.withOpacity(.25)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.calendar_today_rounded, size: 18, color: C.cyan),
            const SizedBox(width: 8),
            Text(fmtDate(now), style: T.body.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(width: 14),
            const Icon(Icons.access_time_rounded, size: 18, color: C.cyan),
            const SizedBox(width: 8),
            Text(fmtTime(now), style: T.num(18, color: C.cyan)),
          ]),
        ),
        const SizedBox(width: 18),
        shift == null
            ? const StatusPill('لا توجد وردية مفتوحة', C.amber, icon: Icons.warning_amber_rounded)
            : StatusPill('وردية مفتوحة منذ ${fmtTime(toI(shift['open_ts']))}', C.green, icon: Icons.circle),
        const Spacer(),
        Stack(clipBehavior: Clip.none, children: [
          IconBtn(Icons.notifications_rounded,
              tooltip: 'التنبيهات', color: urgent ? C.red : C.text2, onTap: () => _showAlerts(context, alerts)),
          if (alerts.isNotEmpty)
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: urgent ? C.red : C.amber, borderRadius: BorderRadius.circular(99)),
                child: Text('${alerts.length}', style: T.tiny.copyWith(color: Colors.black, fontWeight: FontWeight.w900)),
              ),
            ),
        ]),
      ]),
    );
  }

  void _showAlerts(BuildContext context, List<AlertItem> alerts) {
    showNotificationsDialog(context);
  }
}
