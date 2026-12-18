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
import '../../repos/employee_repo.dart';
import '../../repos/shift_repo.dart';
import '../../services/backup_service.dart';
import '../../services/update_service.dart';
import '../about/about_screen.dart';
import '../backup/backup_screen.dart';
import '../cashbox/cashbox_screen.dart';
import '../cashbox/shifts_screen.dart';
import '../customer_display/customer_display_screen.dart';
import '../customers/customers_screen.dart';
import '../customers/loyalty_screen.dart';
import '../customers/packages_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../database/database_screen.dart';
import '../employees/employees_screen.dart';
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
  ('العضويات والأنشطة', [
    NavItem('customers', 'العملاء', Icons.groups_rounded, _all, () => const CustomersScreen()),
    NavItem('packages', 'الباقات والرصيد', Icons.card_giftcard_rounded, _all, () => const PackagesScreen()),
    NavItem('loyalty', 'الولاء والمكافآت', Icons.workspace_premium_rounded, _all, () => const LoyaltyScreen()),
    NavItem('tournaments', 'البطولات', Icons.emoji_events_rounded, _all, () => const TournamentsScreen()),
  ]),
  ('الإدارة', [
    NavItem('inventory', 'المنتجات والمخزون', Icons.inventory_2_rounded, _all, () => const InventoryScreen()),
    NavItem('maintenance', 'الصيانة', Icons.build_circle_rounded, _all, () => const MaintenanceScreen()),
    NavItem('employees', 'الموظفون والحضور', Icons.badge_rounded, Perm.employees, () => const EmployeesScreen()),
  ]),
  ('النظام', [
    NavItem('backup', 'النسخ الاحتياطي', Icons.cloud_sync_rounded, Perm.backup, () => const BackupScreen()),
    NavItem('display', 'شاشة العميل', Icons.connected_tv_rounded, _all, () => const CustomerDisplayScreen()),
    NavItem('updates', 'التحديثات', Icons.system_update_rounded, _all, () => const UpdatesScreen()),
    NavItem('about', 'عن التطبيق', Icons.info_rounded, _all, () => const AboutScreen()),
    NavItem('database', 'قاعدة البيانات', Icons.storage_rounded, Perm.employees, () => const DatabaseScreen()),
    NavItem('settings', 'الإعدادات', Icons.tune_rounded, Perm.openSettings, () => const SettingsScreen()),
  ]),
];

Iterable<NavItem> get _flat => kNav.expand((g) => g.$2);

/// التنقل مع بوابة الإعدادات
Future<void> navigate(BuildContext context, WidgetRef ref, String id) async {
  final me = ref.read(currentUserProvider);
  final role = me?.role ?? Role.cashier;
  // صلاحيات الصفحات لكل موظف (v1.3.7): المسموح له فقط يتنقل إليه.
  NavItem? target;
  for (final n in _flat) {
    if (n.id == id) target = n;
  }
  if (target != null &&
      !canViewPage(role, me?.pagePerms, id, target.visible)) {
    await Audit.log('محاولة وصول مرفوضة لصفحة', entity: id);
    if (context.mounted) toast(context, 'هذه الصفحة ليست ضمن صلاحياتك', error: true);
    return;
  }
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
    // نظام الموظفين (v1.3.7): حضور تلقائي عند فتح البرنامج بحساب
    // الموظف، وعرض أي خصم معتمد لم يره بعد. دخول الأدمن يفحص
    // غياب الأيام الفاتت وينبّه بتنبيهات الموظفين الجديدة.
    Future.delayed(const Duration(milliseconds: 800), () async {
      final u = ref.read(currentUserProvider);
      if (u == null || !mounted) return;
      try {
        if (u.role == Role.admin) {
          await EmployeeRepo.scanAbsences();
          final unseen = await EmployeeRepo.unseenNotificationsCount();
          if (unseen > 0 && mounted) {
            toast(context,
                'عندك $unseen تنبيه موظفين جديد — افتح صفحة الموظفون والحضور');
          }
        } else {
          await EmployeeRepo.checkIn(u.id);
          if (mounted) bump(ref);
          final unseen = await EmployeeRepo.unseenDeductions(u.id);
          if (unseen.isNotEmpty && mounted) {
            await _showDeductions(unseen);
          }
        }
      } catch (e) {
        Diag.warn('attendance', 'check-in flow: $e');
      }
    });
    // فحص تحديث صامت مرة عند الفتح: تنبيه فقط إن وُجد إصدار مستقر أحدث،
    // والتنزيل/التثبيت من صفحة التحديثات بعد تحقق البصمة. فشل الشبكة صامت.
    Future.delayed(const Duration(seconds: 6), () async {
      try {
        final tag = UpdateService.newerStableTag(await UpdateService.fetchReleases());
        if (tag != null && mounted) {
          toast(context, 'يوجد تحديث جديد $tag — افتح صفحة التحديثات لتنزيله');
        }
      } catch (e) {
        Diag.warn('updates', 'silent check: $e');
      }
    });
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
      final u = ref.read(currentUserProvider);
      if (u != null) EmployeeRepo.checkOut(u.id);
      ref.read(settingsUnlockedProvider.notifier).state = false;
      ref.read(pageProvider.notifier).state = 'dashboard';
      ref.read(currentUserProvider.notifier).state = null;
    }
  }

  /// شاشة الخصم للموظف أول ما يفتح: القيمة والسبب والتاريخ،
  /// وزرار «فهمت» يقفلها ولا تظهر تاني.
  Future<void> _showDeductions(List<Map<String, Object?>> deductions) async {
    await showGlassDialog<void>(
      context,
      builder: (c) => DialogShell(
        title: 'تم تطبيق خصم',
        width: 460,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final d in deductions) ...[
            Text('خصم بقيمة ${egp(toD(d['amount']))}',
                style: T.h3.copyWith(color: C.danger)),
            const SizedBox(height: SP.sm),
            Text('السبب: ${d['reason']}', style: T.body),
            if (d['day'] != null)
              Text('التاريخ: ${fmtIsoDay('${d['day']}')}', style: T.small),
            const SizedBox(height: SP.lg),
          ],
        ]),
        actions: [
          PHButton('فهمت', icon: Icons.check_rounded,
              onTap: () => Navigator.pop(c)),
        ],
      ),
    );
    await EmployeeRepo.markDeductionsSeen(
        [for (final d in deductions) toI(d['id'])]);
  }

  Future<void> _logout() async {
    // انصراف الموظف يتسجل عند الخروج، والمشي بدري ينبّه الأدمن.
    final u = ref.read(currentUserProvider);
    if (u != null) {
      try {
        await EmployeeRepo.checkOut(u.id);
      } catch (e) {
        Diag.warn('attendance', 'check-out: $e');
      }
    }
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
    final allowed = canViewPage(user.role, user.pagePerms, item.id, item.visible);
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

/// ارتفاع عنصر القائمة وعنوان القسم — مضغوطة حتى تظهر القائمة كلها
/// على ارتفاع نافذة معتاد، والإعدادات مثبّتة أسفلها فتظهر دائمًا بلا سكرول.
const double kNavTileHeight = 38;
const double kNavSectionHeight = 28;

/// عنوان قسم في القائمة الجانبية (v1.3.7): أصغر وأبهت من عناصر القائمة،
/// بلا أيقونة وبلا تفاعل — لا يبدو زرًا ولا يُضغط. يبقى ثابتًا أعلى
/// منطقته أثناء السكرول فلا يُقصّ أبدًا.
class NavSectionHeader extends StatelessWidget {
  final String title;
  const NavSectionHeader(this.title, {super.key});

  static const TextStyle style = TextStyle(
    fontFamily: kFontFamily,
    fontFamilyFallback: kFontFallback,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    color: C.neutralFaint,
    letterSpacing: .8,
    height: 1.2,
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: kNavSectionHeight,
      // خلفية مطابقة لجسم القائمة حتى لا تظهر العناصر من تحت العنوان الثابت.
      color: const Color(0xF21C1C1E),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 2),
      child: Row(children: [
        Text(title, style: style),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 1,
            decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [C.lineHi, Color(0x00FFFFFF)]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _SectionHeaderDelegate extends SliverPersistentHeaderDelegate {
  final String title;
  const _SectionHeaderDelegate(this.title);
  @override
  double get minExtent => kNavSectionHeight;
  @override
  double get maxExtent => kNavSectionHeight;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      NavSectionHeader(title);
  @override
  bool shouldRebuild(_SectionHeaderDelegate old) => old.title != title;
}

class _Sidebar extends ConsumerStatefulWidget {
  final dynamic user;
  final String current;
  final VoidCallback onLogout;
  const _Sidebar({required this.user, required this.current, required this.onLogout});
  @override
  ConsumerState<_Sidebar> createState() => _SidebarState();
}

class _SidebarState extends ConsumerState<_Sidebar> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final shop = Settings.get('shop_name');
    // الإعدادات مثبّتة أسفل القائمة خارج منطقة السكرول — ظاهرة دائمًا.
    final settings = _flat.firstWhere((n) => n.id == 'settings');
    var stagger = 0;
    return Container(
      width: kSidebarWidth,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
          const Color(0xFF2C2C2E).withOpacity(.88),
          const Color(0xFF1C1C1E).withOpacity(.94),
        ]),
        border: const Border(left: BorderSide(color: G.edge)),
      ),
      child: Stack(children: [
        // لمعة زجاجية قطرية على وجه القائمة (v1.3.7) تحت المحتوى.
        const Positioned.fill(
            child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: G.sheen)))),
        Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [BoxShadow(color: C.primary.withOpacity(.4), blurRadius: 20, spreadRadius: -4)],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset('assets/icon/playhub_icon.png', width: 42, height: 42, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  NameText(shop, style: T.h3),
                  const Text(kAppTitle, style: TextStyle(
                    fontFamily: kFontFamily,
                    fontFamilyFallback: kFontFallback,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: C.primary,
                    letterSpacing: .2,
                    height: 1.45,
                  )),
                ]),
              ),
            ]),
          ),
          Expanded(
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              interactive: true,
              child: CustomScrollView(
                controller: _scroll,
                slivers: [
                  for (final g in kNav)
                    if (g.$2.any((n) => n.id != 'settings' && canViewPage(user.role, user.pagePerms, n.id, n.visible))) ...[
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _SectionHeaderDelegate(g.$1),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        sliver: SliverList.list(children: [
                          for (final n in g.$2)
                            if (n.id != 'settings' && canViewPage(user.role, user.pagePerms, n.id, n.visible))
                              Staggered(
                                index: stagger++,
                                from: const Offset(16, 0),
                                child: _NavTile(
                                  item: n,
                                  selected: n.id == widget.current,
                                  onTap: () => navigate(context, ref, n.id),
                                ),
                              ),
                        ]),
                      ),
                    ],
                  const SliverToBoxAdapter(child: SizedBox(height: 8)),
                ],
              ),
            ),
          ),
          if (canViewPage(user.role, user.pagePerms, settings.id, settings.visible))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: _NavTile(
                item: settings,
                selected: settings.id == widget.current,
                onTap: () => navigate(context, ref, settings.id),
              ),
            ),
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x14FFFFFF), Color(0x08FFFFFF)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: G.edge),
            ),
            child: Row(children: [
              Pressable(
                onTap: () => showAdminProfile(context, ref),
                builder: (_, hover) => Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: C.brand,
                    border: Border.all(color: hover ? C.primary : Colors.transparent, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: user.avatar != null && avatarAsset(user.avatar) != null
                      ? ClipOval(child: Image.asset(avatarAsset(user.avatar)!, width: 38, height: 38, fit: BoxFit.cover))
                      : Text(
                          user.username.isEmpty ? '?' : user.username.substring(0, 1).toUpperCase(),
                          style: T.h3.copyWith(color: const Color(0xFF021226)),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  NameText(user.username, style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  Text(Role.label(user.role), style: T.tiny),
                ]),
              ),
              IconBtn(Icons.logout_rounded, tooltip: 'تسجيل خروج', onTap: widget.onLogout, color: C.danger),
            ]),
          ),
        ]),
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
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Pressable(
        onTap: onTap,
        pressedScale: .975,
        builder: (_, hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          height: kNavTileHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            gradient: selected
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [C.primary.withOpacity(.22), C.primaryDeep.withOpacity(.14)],
                  )
                : (hover
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x12FFFFFF), Color(0x07FFFFFF)],
                      )
                    : null),
            border: Border.all(color: selected ? C.primary.withOpacity(.4) : Colors.transparent),
            boxShadow: selected ? [BoxShadow(color: C.primary.withOpacity(.14), blurRadius: 16)] : null,
          ),
          child: Row(children: [
            Icon(item.icon, size: 20, color: selected ? C.primary : C.neutralFaint),
            const SizedBox(width: 12),
            Expanded(
              child: Text(item.label,
                  softWrap: true,
                  style: T.body.copyWith(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? C.text : C.text2)),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              width: 5,
              height: selected ? 18 : 0,
              decoration: BoxDecoration(color: C.primary, borderRadius: BorderRadius.circular(5), boxShadow: [BoxShadow(color: C.primary.withOpacity(.7), blurRadius: 8)]),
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
    final urgent = alerts.any((a) => a.color == C.danger);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 16, 32, 0),
      child: Row(children: [
        // بطاقة التاريخ والساعة — نفس شكل وخامة كارت الأسعار في نافذة بدء
        // الجلسة بالضبط (v1.3.2): نفس اللون والتدرج والحدود والزوايا،
        // والمحتوى تاريخ + ساعة بدل الأسعار. الخط واضح وثقيل ليُقرأ بسهولة.
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [C.primary.withOpacity(.14), C.primary.withOpacity(.05)],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: C.primary.withOpacity(.3)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.calendar_today_rounded, size: 18, color: C.primary),
            const SizedBox(width: 8),
            Text(fmtDate(now), style: T.body.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(width: 12),
            const Icon(Icons.access_time_rounded, size: 18, color: C.primary),
            const SizedBox(width: 8),
            Text(fmtTime(now), style: T.num(18, color: C.primary)),
          ]),
        ),
        const SizedBox(width: 16),
        shift == null
            ? const StatusPill('لا توجد وردية مفتوحة', C.warning, icon: Icons.warning_amber_rounded)
            : StatusPill('وردية مفتوحة منذ ${fmtTime(toI(shift['open_ts']))}', C.success, icon: Icons.circle),
        const Spacer(),
        Stack(clipBehavior: Clip.none, children: [
          IconBtn(Icons.notifications_rounded,
              tooltip: 'التنبيهات', color: urgent ? C.danger : C.text2, onTap: () => _showAlerts(context, alerts)),
          if (alerts.isNotEmpty)
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: urgent ? C.danger : C.warning, borderRadius: BorderRadius.circular(99)),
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
