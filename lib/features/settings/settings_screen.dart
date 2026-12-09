import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../data/database.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../services/auth_service.dart';
import '../backup/backup_screen.dart';
import '../employees/employees_screen.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX;
import 'settings_partitions.dart';
import 'settings_pricing.dart';
import 'settings_products.dart';
import 'settings_widgets.dart';

/// الإعدادات: تبويبات منظمة، كل تبويب مسؤول عن شيء واحد (القسم 5.3). لا تُفتح إلا بباسورد الأدمن.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String _tab = 'products';

  static const _tabs = <(String, String, IconData)>[
    ('products', 'المنتجات والأسعار', Icons.local_cafe_rounded),
    ('play', 'أسعار اللعب', Icons.payments_rounded),
    ('partitions', 'الأجهزة / الـ Partitions', Icons.sports_esports_rounded),
    ('staff', 'الموظفون', Icons.badge_rounded),
    ('shop', 'المحل', Icons.storefront_rounded),
    ('security', 'الأمان والتدقيق', Icons.shield_rounded),
    ('backup', 'النسخ الاحتياطي', Icons.cloud_sync_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    // أي وصول بدون فتح بالباسورد يُرفض (حماية إضافية)
    if (!ref.watch(settingsUnlockedProvider)) {
      return const EmptyState(icon: Icons.lock_rounded, title: 'الإعدادات مقفلة', hint: 'افتحها من القائمة بباسورد الأدمن');
    }
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const PageHeader('الإعدادات', subtitle: 'تُقفل تلقائيًا عند الخروج منها أو بعد فترة خمول'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final t in _tabs) ...[
              ChoiceChipX(t.$2, icon: t.$3, selected: _tab == t.$1, onTap: () => setState(() => _tab = t.$1)),
              const SizedBox(width: 8),
            ],
          ]),
        ),
        const SizedBox(height: 22),
        Expanded(
          child: SingleChildScrollView(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .015), end: Offset.zero).animate(a), child: c)),
              layoutBuilder: (cur, prev) => Stack(alignment: Alignment.topCenter, children: [...prev, if (cur != null) cur]),
              child: KeyedSubtree(key: ValueKey(_tab), child: _content()),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _content() {
    switch (_tab) {
      case 'products':
        return const ProductsTab();
      case 'play':
        return const PricingTab();
      case 'partitions':
        return const PartitionsTab();
      case 'staff':
        return const EmployeesScreen(embedded: true);
      case 'shop':
        return const _ShopTab();
      case 'security':
        return const _SecurityTab();
      default:
        return const BackupScreen(embedded: true);
    }
  }
}

class _ShopTab extends StatefulWidget {
  const _ShopTab();
  @override
  State<_ShopTab> createState() => _ShopTabState();
}

class _ShopTabState extends State<_ShopTab> {
  Future<void> _toggle(String k, bool v) async {
    await Settings.setB(k, v);
    await Audit.log('تعديل إعدادات: صلاحيات', entity: 'settings', after: {k: v});
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SettingsSection(
        title: 'بيانات المحل والفاتورة',
        child: const SettingsForm(auditName: 'بيانات المحل', fields: [
          SettingSpec('shop_name', 'اسم المحل', number: false),
          SettingSpec('invoice_footer', 'تذييل الفاتورة', number: false),
          SettingSpec('open_hours_per_day', 'ساعات التشغيل اليومية (لحساب الإشغال)'),
        ]),
      ),
      SettingsSection(
        title: 'صلاحيات الكاشير',
        subtitle: 'الكاشير لا يضيف منتجًا ولا يعدّل سعرًا ولا يضيف أجهزة في كل الأحوال',
        child: Column(children: [
          Row(children: [Expanded(child: Text('السماح للكاشير بتطبيق خصم (بسبب مسجّل)', style: T.body)), Switch(value: Settings.getB('cashier_can_discount'), onChanged: (v) => _toggle('cashier_can_discount', v))]),
          Row(children: [Expanded(child: Text('السماح للكاشير بتسجيل مصروف', style: T.body)), Switch(value: Settings.getB('cashier_can_expense'), onChanged: (v) => _toggle('cashier_can_expense', v))]),
        ]),
      ),
      SettingsSection(
        title: 'قواعد الولاء',
        subtitle: 'تُعدَّل من الأدمن فقط',
        child: const SettingsForm(auditName: 'قواعد الولاء', fields: [
          SettingSpec('loyalty_pts_per_hour', 'نقاط لكل ساعة لعب'),
          SettingSpec('loyalty_pts_per_10egp', 'نقاط لكل 10 ج.م إنفاق'),
          SettingSpec('tier_silver', 'نقاط المستوى الفضي'),
          SettingSpec('tier_gold', 'نقاط المستوى الذهبي'),
          SettingSpec('tier_vip', 'نقاط مستوى VIP'),
        ]),
      ),
      SettingsSection(
        title: 'التنبيهات',
        child: const SettingsForm(auditName: 'التنبيهات', fields: [SettingSpec('warn_minutes', 'تنبيه قبل انتهاء الجلسة بـ (دقائق)')]),
      ),
    ]);
  }
}

class _SecurityTab extends ConsumerStatefulWidget {
  const _SecurityTab();
  @override
  ConsumerState<_SecurityTab> createState() => _SecurityTabState();
}

class _SecurityTabState extends ConsumerState<_SecurityTab> {
  final _cur = TextEditingController();
  final _a = TextEditingController();
  final _b = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _cur.dispose();
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (!AuthService.verifyAdminPassword(_cur.text)) return setState(() => _err = 'كلمة المرور الحالية غير صحيحة');
    final e = AuthService.validateNew(_a.text, _b.text);
    if (e != null) return setState(() => _err = e);
    await AuthService.setAdminPassword(_a.text);
    await Audit.log('تغيير باسورد الأدمن', entity: 'settings');
    _cur.clear();
    _a.clear();
    _b.clear();
    setState(() => _err = null);
    if (mounted) toast(context, 'تم تغيير باسورد الأدمن');
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SettingsSection(
        title: 'تغيير باسورد الأدمن',
        subtitle: 'مفتاح الإعدادات فقط — لا يفتح جلسات ولا يبيع',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 14, runSpacing: 14, children: [
            SizedBox(width: 260, child: PHField(controller: _cur, label: 'الحالية', obscure: true)),
            SizedBox(width: 260, child: PHField(controller: _a, label: 'الجديدة', obscure: true)),
            SizedBox(width: 260, child: PHField(controller: _b, label: 'تأكيد الجديدة', obscure: true)),
          ]),
          if (_err != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_err!, style: T.small.copyWith(color: C.red))),
          const SizedBox(height: 16),
          PHButton('تغيير', icon: Icons.lock_reset_rounded, onTap: _change),
        ]),
      ),
      SettingsSection(
        title: 'القفل التلقائي',
        subtitle: 'بالدقائق — 0 يعني بدون قفل',
        child: const SettingsForm(auditName: 'القفل التلقائي', fields: [
          SettingSpec('autolock_minutes', 'قفل الإعدادات بعد خمول (دقائق)'),
          SettingSpec('applock_minutes', 'قفل التطبيق والعودة للدخول بعد خمول (دقائق)'),
        ]),
      ),
      SettingsSection(
        title: 'سجل التدقيق',
        subtitle: 'آخر 200 عملية حساسة',
        child: FutureBuilder<List<Map<String, Object?>>>(
          future: AppDb.db.query('audit_log', orderBy: 'id DESC', limit: 200),
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            return PHTable(
              flex: const [1.5, 1, 2, 2.4],
              headers: const ['الوقت', 'المستخدم', 'العملية', 'التفاصيل'],
              rows: [
                for (final r in s.data!)
                  [
                    Text(fmtDateTime(toI(r['ts'])), style: T.tiny.copyWith(color: C.text2)),
                    Text('${r['username']}', style: T.small.copyWith(color: C.text)),
                    Text('${r['action']}', style: T.small.copyWith(color: C.text)),
                    Text(_detail(r), style: T.tiny, maxLines: 2, overflow: TextOverflow.ellipsis),
                  ],
              ],
            );
          },
        ),
      ),
      SettingsSection(
        title: 'سجل التشخيص',
        subtitle: 'أخطاء النظام بأسبابها — بدون كلمات مرور',
        child: FutureBuilder<List<Map<String, Object?>>>(
          future: AppDb.db.query('diag_log', orderBy: 'id DESC', limit: 100),
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            if (s.data!.isEmpty) return Text('لا توجد أخطاء مسجّلة', style: T.small);
            return Column(children: [
              for (final r in s.data!)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    StatusPill('${r['level']}', r['level'] == 'error' ? C.red : (r['level'] == 'warn' ? C.amber : C.cyan)),
                    const SizedBox(width: 10),
                    Text(fmtDateTime(toI(r['ts'])), style: T.tiny),
                    const SizedBox(width: 10),
                    Expanded(child: Text('[${r['area']}] ${r['message']}', style: T.small.copyWith(color: C.text), maxLines: 3, overflow: TextOverflow.ellipsis)),
                  ]),
                ),
            ]);
          },
        ),
      ),
    ]);
  }

  String _detail(Map<String, Object?> r) {
    final b = '${r['before'] ?? ''}';
    final a = '${r['after'] ?? ''}';
    if (b.isEmpty && a.isEmpty) return '${r['entity'] ?? ''}';
    return '${r['entity'] ?? ''}  ${b.isEmpty ? '' : 'قبل: $b '}${a.isEmpty ? '' : 'بعد: $a'}';
  }
}
