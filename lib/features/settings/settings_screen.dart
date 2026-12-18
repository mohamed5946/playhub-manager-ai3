import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../data/database.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../services/fingerprint_service.dart';
import '../../services/recovery_crypto_service.dart';
import '../../services/recovery_service.dart';
import '../backup/backup_screen.dart';
import '../employees/employees_screen.dart';
import '../shell/admin_profile.dart';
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

  @override
  void initState() {
    super.initState();
    // v1.3.7: دخول موجّه لتبويب بعينه (زر «سجّل الدراعات» ← الأجهزة
    // والدراعات). القيمة تُستهلك مرة واحدة ثم تعود للافتراضي، فالدخول
    // العادي التالي يفتح أول تبويب كما كان.
    final wanted = ref.read(settingsTabProvider);
    if (_tabs.any((t) => t.$1 == wanted)) _tab = wanted;
    if (wanted != 'products') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(settingsTabProvider.notifier).state = 'products';
      });
    }
  }

  static const _tabs = <(String, String, IconData)>[
    ('products', 'المنتجات والأسعار', Icons.local_cafe_rounded),
    ('play', 'أسعار اللعب', Icons.payments_rounded),
    ('partitions', 'الأجهزة والغرف', Icons.sports_esports_rounded),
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
              duration: scaledMs(300),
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

  Future<void> _setSpeed(String v) async {
    await Settings.set('anim_speed', v);
    await Audit.log('تعديل إعدادات: سرعة الحركة', entity: 'settings', after: {'anim_speed': v});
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
          Row(children: [Expanded(child: Text('السماح للكاشير بتطبيق خصم (بسبب مسجّل)', style: T.body)), PHToggle(value: Settings.getB('cashier_can_discount'), onChanged: (v) => _toggle('cashier_can_discount', v))]),
          const SizedBox(height: 14),
          Row(children: [Expanded(child: Text('السماح للكاشير بتسجيل مصروف', style: T.body)), PHToggle(value: Settings.getB('cashier_can_expense'), onChanged: (v) => _toggle('cashier_can_expense', v))]),
        ]),
      ),
      SettingsSection(
        title: 'قواعد الولاء',
        subtitle: 'تُعدَّل من الأدمن فقط — والعميل يدفع بالنقاط حسب قاعدة الاستبدال',
        child: const SettingsForm(auditName: 'قواعد الولاء', fields: [
          SettingSpec('loyalty_pts_per_hour', 'نقاط لكل ساعة لعب'),
          SettingSpec('loyalty_pts_per_10egp', 'نقاط لكل 10 ج.م إنفاق'),
          SettingSpec('loyalty_redeem_points', 'كل كم نقطة (للاستبدال)'),
          SettingSpec('loyalty_redeem_egp', '= كم جنيه (للاستبدال)'),
          SettingSpec('tier_silver', 'نقاط المستوى الفضي'),
          SettingSpec('tier_gold', 'نقاط المستوى الذهبي'),
          SettingSpec('tier_vip', 'نقاط المستوى المميز'),
        ]),
      ),
      const _BackgroundSection(),
      SettingsSection(
        title: 'سرعة الحركة',
        subtitle: 'تطبَّق على انتقالات الصفحات ودخول القوائم والتنبيهات',
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChipX('بطيئة', selected: Settings.get('anim_speed') == 'slow', onTap: () => _setSpeed('slow')),
          ChoiceChipX('متوسطة', selected: Settings.get('anim_speed') == 'medium', onTap: () => _setSpeed('medium')),
          ChoiceChipX('سريعة', selected: Settings.get('anim_speed') == 'fast', onTap: () => _setSpeed('fast')),
        ]),
      ),
      SettingsSection(
        title: 'الورديات',
        child: Row(children: [
          PHToggle(value: Settings.getB('auto_open_shift'), onChanged: (v) => _toggle('auto_open_shift', v)),
          const SizedBox(width: 12),
          Expanded(child: Text('فتح وردية تلقائيًا عند تشغيل البرنامج', style: T.body)),
        ]),
      ),
      SettingsSection(
        title: 'التنبيهات',
        child: const SettingsForm(auditName: 'التنبيهات', fields: [SettingSpec('warn_minutes', 'تنبيه قبل انتهاء الجلسة بـ (دقائق)')]),
      ),
    ]);
  }
}

/// خلفية البرنامج: الافتراضية أو صورة يختارها الأدمن، مع درجة تعتيم ليبقى النص مقروءًا.
class _BackgroundSection extends ConsumerStatefulWidget {
  const _BackgroundSection();
  @override
  ConsumerState<_BackgroundSection> createState() => _BackgroundSectionState();
}

class _BackgroundSectionState extends ConsumerState<_BackgroundSection> {
  Future<void> _pick() async {
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.image, allowMultiple: false);
      final path = r?.files.single.path;
      if (path == null || path.isEmpty) return;
      await Settings.set('app_bg', path);
      await Audit.log('تغيير خلفية البرنامج', entity: 'settings', after: {'app_bg': path});
      bump(ref);
      if (mounted) setState(() {});
    } catch (e) {
      Diag.error('settings', 'pick background: $e');
      if (mounted) toast(context, 'تعذر اختيار الصورة', error: true);
    }
  }

  Future<void> _restore() async {
    await Settings.set('app_bg', 'default');
    await Audit.log('استعادة خلفية البرنامج الافتراضية', entity: 'settings');
    bump(ref);
    if (mounted) setState(() {});
  }

  Future<void> _dim(int v) async {
    await Settings.set('app_bg_dim', '$v');
    await Audit.log('تعديل إعدادات: تعتيم الخلفية', entity: 'settings', after: {'app_bg_dim': v});
    bump(ref);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final current = Settings.get('app_bg');
    final dim = Settings.getI('app_bg_dim');
    return SettingsSection(
      title: 'خلفية البرنامج',
      subtitle: current == 'default' || current.isEmpty ? 'الخلفية الافتراضية' : 'صورة مخصصة: $current',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          PHButton('اختيار صورة', icon: Icons.image_rounded, onTap: _pick),
          const SizedBox(width: 10),
          PHButton('استعادة الافتراضية', kind: BtnKind.soft, icon: Icons.restore_rounded, onTap: _restore),
        ]),
        const SizedBox(height: 18),
        Text('التعتيم (ليبقى النص مقروءًا على الصورة)', style: T.label),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          ChoiceChipX('فاتح', selected: dim == 35, onTap: () => _dim(35)),
          ChoiceChipX('متوسط', selected: dim == 55, onTap: () => _dim(55)),
          ChoiceChipX('داكن', selected: dim == 70, onTap: () => _dim(70)),
        ]),
      ]),
    );
  }
}

class _SecurityTab extends ConsumerStatefulWidget {
  const _SecurityTab();
  @override
  ConsumerState<_SecurityTab> createState() => _SecurityTabState();
}

class _SecurityTabState extends ConsumerState<_SecurityTab> {
  bool _fpAvailable = false;

  @override
  void initState() {
    super.initState();
    FingerprintService().isAvailable().then((v) {
      if (mounted) setState(() => _fpAvailable = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SettingsSection(
        title: 'باسورد الإعدادات',
        subtitle: 'الإعدادات تُفتح الآن باختيار حساب أدمن وكلمة مروره — لا مفتاح مشترك',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('لتغيير الاسم أو كلمة المرور، افتح بروفايل الأدمن من دائرة الأفاتار أسفل القائمة الجانبية.', style: T.small),
          const SizedBox(height: 16),
          PHButton('فتح بروفايل الأدمن', icon: Icons.person_rounded, onTap: () => showAdminProfile(context, ref)),
        ]),
      ),
      SettingsSection(
        title: 'دخول بالبصمة (الأدمن فقط)',
        subtitle: 'Windows Hello — بصمة الإصبع تفتح حساب الأدمن فقط. الموظفون يبقون على رقم الموظف/كلمة المرور، لأن Windows Hello لا يميّز بصمة شخص عن آخر.',
        child: Row(children: [
          PHToggle(
            value: Settings.getB('fingerprint_enabled'),
            onChanged: _fpAvailable
                ? (v) async {
                    await Settings.setB('fingerprint_enabled', v);
                    await Audit.log('تعديل إعدادات: دخول بالبصمة', entity: 'settings', after: {'fingerprint_enabled': v});
                    setState(() {});
                  }
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _fpAvailable
                  ? 'تفعيل الدخول بالبصمة للأدمن'
                  : 'غير متاح على هذا الجهاز — لا يوجد مستشعر بصمة أو Windows Hello غير مفعّل',
              style: T.body,
            ),
          ),
        ]),
      ),
      const _RecoveryCodeSection(),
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

/// قسم «كود الاستعادة» (v1.3.5): إنشاء أكواد متغيّرة لاستعادة كلمة
/// مرور الأدمن عند نسيانها. كل ضغطة تولّد كودًا جديدًا يُحفظ في ملف
/// `secret.txt` (كود في كل سطر، آخر 15 كودًا) ويُعرض في المفكرة؛ أي
/// كود منها يُقبل مرة واحدة من رابط «نسيت كلمة المرور؟» ثم يُستهلك.
class _RecoveryCodeSection extends StatefulWidget {
  const _RecoveryCodeSection();
  @override
  State<_RecoveryCodeSection> createState() => _RecoveryCodeSectionState();
}

class _RecoveryCodeSectionState extends State<_RecoveryCodeSection> {
  bool _busy = false;
  int _seq = 0;

  Future<({({int setupVariable, int main, int list, int total}) codes, String path, ({String ciphertext, String updatedAt})? encrypted})> _load() async {
    final codes = await RecoveryService.recoveryCodeBreakdown();
    final path = await RecoveryService.secretFilePath();
    final encrypted = await RecoveryCryptoService.storedCiphertext();
    return (codes: codes, path: path, encrypted: encrypted);
  }

  Future<void> _issue() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await RecoveryService.issueVariableCodeToFile();
      if (!mounted) return;
      toast(context, 'تم إنشاء الكود وعرضه في المفكرة');
      setState(() {
        _busy = false;
        _seq++;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      toast(context, 'تعذّر إنشاء الكود: ${e.toString().replaceFirst('Exception: ', '')}');
    }
  }

  Future<void> _openFile() async {
    final path = await RecoveryService.secretFilePath();
    await RecoveryService.openInNotepad(path);
  }

  @override
  Widget build(BuildContext context) {
    return SettingsSection(
      title: 'كود الاستعادة',
      subtitle: 'لاستعادة كلمة مرور الأدمن عند نسيانها من رابط «نسيت كلمة المرور؟»: كود إنشاء الحساب والكود الرئيسي، وأكواد متغيّرة إضافية تُحفظ في ملف secret.txt (آخر 15 كودًا، كل كود مرة واحدة).',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FutureBuilder<({({int setupVariable, int main, int list, int total}) codes, String path, ({String ciphertext, String updatedAt})? encrypted})>(
          key: ValueKey(_seq),
          future: _load(),
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final codes = s.data!.codes;
            final encrypted = s.data!.encrypted;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الأكواد الصالحة الآن: ${codes.total}', style: T.body),
              const SizedBox(height: 4),
              Text(
                'كود إنشاء الحساب: ${codes.setupVariable} · الكود الرئيسي: ${codes.main} · أكواد secret.txt: ${codes.list}',
                style: T.small.copyWith(color: C.text2),
              ),
              if (codes.total == 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: C.red.withOpacity(.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: C.red.withOpacity(.4)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.key_off_rounded, color: C.red, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'لا توجد أكواد استعادة صالحة — لو نسيت كلمة مرور المالك لن تستطيع استعادتها من البرنامج. أنشئ كودًا متغيّرًا الآن واحفظه.',
                        style: T.small.copyWith(color: C.red),
                      ),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 6),
              SelectableText('الملف: ${s.data!.path}', style: T.small.copyWith(color: C.text2)),
              const SizedBox(height: 12),
              // v1.3.7 (بند 10): النسخة المشفرة بالمفتاح العام — تُنسخ
              // لبرنامج فك التشفير المنفصل عند الحاجة، ولا تُفك هنا.
              if (!RecoveryCryptoService.hasPublicKey)
                Text(
                  'الاستعادة بالمفتاح الخاص: غير مفعّلة بعد (لا مفتاح عام مضمّن في هذه النسخة) — أكواد الاستعادة أعلاه هي الطريق الحالي.',
                  style: T.small.copyWith(color: C.text2),
                )
              else if (encrypted == null)
                Text(
                  'الاستعادة بالمفتاح الخاص: مفعّلة، وستُحفظ نسخة مشفرة من كلمة المرور عند أول تغيير لها.',
                  style: T.small.copyWith(color: C.text2),
                )
              else
                Row(children: [
                  Expanded(
                    child: Text(
                      'الاستعادة بالمفتاح الخاص: نسخة مشفرة محفوظة (آخر تحديث ${encrypted.updatedAt}). انسخها لبرنامج فك التشفير عند الحاجة.',
                      style: T.small.copyWith(color: C.text2),
                    ),
                  ),
                  const SizedBox(width: 10),
                  PHButton('نسخ النص المشفر', kind: BtnKind.soft, icon: Icons.content_copy_rounded, onTap: () async {
                    await Clipboard.setData(ClipboardData(text: encrypted.ciphertext));
                    if (!c.mounted) return;
                    toast(c, 'تم نسخ النص المشفر');
                  }),
                ]),
            ]);
          },
        ),
        const SizedBox(height: 12),
        Text(
          'تنبيه: هذا الملف يحوي أكوادًا تعيد تعيين كلمة مرور الأدمن — لا تشاركه مع أحد، وأبقِ الجهاز بعيدًا عن متناول غير الموثوقين.',
          style: T.small.copyWith(color: C.amber),
        ),
        const SizedBox(height: 16),
        Row(children: [
          PHButton('إنشاء كود متغيّر', icon: Icons.key_rounded, onTap: _busy ? null : _issue),
          const SizedBox(width: 10),
          PHButton('فتح الملف في المفكرة', kind: BtnKind.soft, icon: Icons.description_rounded, onTap: _openFile),
        ]),
      ]),
    );
  }
}
