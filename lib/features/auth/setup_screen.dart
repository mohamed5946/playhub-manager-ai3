import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../app.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../data/settings.dart';
import '../../repos/partition_repo.dart';
import '../../services/auth_service.dart';
import '../../services/password_service.dart';
import '../../services/recovery_service.dart';
import 'auth_scaffold.dart';

/// الإعداد الأول لمرة واحدة: باسورد الأدمن ثم عدد الـ Partitions (القسمان 5.1 و 5.4)
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});
  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  int _step = 0;
  final _a = TextEditingController();
  final _b = TextEditingController();
  final _shop = TextEditingController(text: 'PlayHub');
  final _price = TextEditingController(text: '30');
  final _mainCode = TextEditingController();
  int _count = 4;
  String? _error;
  int _shake = 0;
  bool _busy = false;

  /// الكود المتغيّر للاستعادة — يُولَّد مرة واحدة عند دخول الخطوة
  /// الأخيرة، ويُعرض فيها فقط؛ بصمته فقط هي ما يُحفظ عند الإنهاء.
  String? _variableCode;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    _shop.dispose();
    _price.dispose();
    _mainCode.dispose();
    super.dispose();
  }

  void _err(String m) => setState(() {
        _error = m;
        _shake++;
      });

  void _next() {
    if (_step == 0) {
      final e = AuthService.validateNew(_a.text, _b.text);
      if (e != null) return _err(e);
    }
    if (_step == 2) {
      final price = double.tryParse(_price.text);
      if (price == null || price <= 0) return _err('اكتب سعر ساعة صحيحًا');
      if (_shop.text.trim().isEmpty) return _err('اكتب اسم المحل');
      // دخول خطوة الأكواد يولّد الكود المتغيّر مرة واحدة — يُعرض
      // هنا فقط، ولن يظهر مرة أخرى بعد الإنهاء.
      _variableCode ??= RecoveryService.generateVariableCode();
    }
    if (_step == 3) {
      final main = _mainCode.text.trim();
      if (main.isNotEmpty &&
          RecoveryService.normalizeCode(main).length < RecoveryService.minMainCodeLength) {
        return _err('الكود الرئيسي يجب ألا يقل عن ${RecoveryService.minMainCodeLength} أحرف أو أرقام');
      }
      _finish();
      return;
    }
    setState(() {
      _error = null;
      _step++;
    });
  }

  Future<void> _finish() async {
    final price = double.tryParse(_price.text);
    if (price == null || price <= 0) return _err('اكتب سعر ساعة صحيحًا');
    if (_shop.text.trim().isEmpty) return _err('اكتب اسم المحل');
    setState(() => _busy = true);
    try {
      await AuthService.setAdminPassword(_a.text);
      await Settings.set('shop_name', _shop.text.trim());
      await Settings.set('base_hourly', price.toString());
      // حساب دخول المالك اليومي (admin) — يمكن تغيير كلمته من شاشة الموظفين
      await AuthService.createUser('admin', _a.text, 'admin', mustChange: false);
      await PartitionRepo.createInitial(_count);
      // أكواد الاستعادة (v1.3.3): البصمات فقط تُحفظ — النصوص لا تُسجَّل أبدًا.
      if (_variableCode != null) {
        await RecoveryService.storeVariableCodeHash(
            await PasswordService.hash(RecoveryService.normalizeCode(_variableCode!)));
      }
      final main = _mainCode.text.trim();
      if (main.isNotEmpty) {
        await RecoveryService.setMainCode(main);
      }
      await Audit.log('إعداد أول تشغيل', entity: 'system', after: {'partitions': _count});
      await Settings.set('setup_done', '1');
      if (mounted) ref.read(setupDoneProvider.notifier).state = true;
    } catch (e) {
      setState(() => _busy = false);
      _err('تعذر إتمام الإعداد: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['كلمة مرور المالك', 'عدد الأجهزة', 'بيانات المحل', 'أكواد استعادة كلمة المرور'];
    final subs = [
      'هذه الكلمة هي مفتاح الإعدادات: المنتجات والأسعار والأجهزة. لن تُعرض مرة أخرى.',
      'كل Partition = غرفة بها جهاز PlayStation واحد. تقدر تضيف المزيد في أي وقت من الإعدادات.',
      'اسم المحل يظهر على الفواتير، وسعر الساعة هو السعر الفردي الأساسي.',
      'لو نسيت كلمة مرور المالك، هذان الكودان هما طريق الاستعادة الوحيد من داخل البرنامج — احفظهما الآن.',
    ];
    return AuthScaffold(
      title: titles[_step],
      subtitle: subs[_step],
      width: 500,
      child: Shake(
        trigger: _shake,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _dots(),
          const SizedBox(height: 22),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            switchInCurve: Curves.easeOutCubic,
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(position: Tween(begin: const Offset(-.06, 0), end: Offset.zero).animate(a), child: c),
            ),
            child: KeyedSubtree(key: ValueKey(_step), child: _body()),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, color: C.red, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: T.small.copyWith(color: C.red))),
              ]),
            ),
          const SizedBox(height: 26),
          Row(children: [
            if (_step > 0) ...[
              PHButton('السابق', kind: BtnKind.soft, onTap: () => setState(() {
                    _error = null;
                    _step--;
                  })),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: PHButton(
                _step == 3 ? (_busy ? 'جارٍ التجهيز...' : 'ابدأ الاستخدام') : 'التالي',
                icon: _step == 3 ? Icons.rocket_launch_rounded : Icons.arrow_back_rounded,
                big: true,
                expand: true,
                onTap: _busy ? null : _next,
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _dots() => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (int i = 0; i < 4; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: i == _step ? 30 : 8,
            height: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: i <= _step ? C.brand : null,
              color: i <= _step ? null : Colors.white.withOpacity(.14),
            ),
          ),
      ]);

  Widget _body() {
    switch (_step) {
      case 0:
        return Column(children: [
          PHField(controller: _a, label: 'كلمة مرور الأدمن', icon: Icons.admin_panel_settings_rounded, obscure: true, autofocus: true),
          const SizedBox(height: 14),
          PHField(controller: _b, label: 'أعد كتابتها للتأكيد', icon: Icons.lock_reset_rounded, obscure: true, onSubmitted: (_) => _next()),
          const SizedBox(height: 12),
          Text('سيُنشأ أيضًا حساب دخول يومي للمالك باسم admin بنفس الكلمة، وتقدر تغيّرها لاحقًا.', style: T.tiny),
        ]);
      case 1:
        return Column(children: [
          Text('بكم Partition يبدأ المحل؟', style: T.bodyDim),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconBtn(Icons.remove_rounded, onTap: _count > 1 ? () => setState(() => _count--) : null),
            SizedBox(
              width: 120,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                child: Text('$_count', key: ValueKey(_count), style: T.num(64, color: C.cyan), textAlign: TextAlign.center),
              ),
            ),
            IconBtn(Icons.add_rounded, onTap: _count < 60 ? () => setState(() => _count++) : null),
          ]),
          const SizedBox(height: 10),
          Text('= $_count ${_count == 1 ? 'غرفة' : 'غرف'} و $_count ${_count == 1 ? 'جهاز' : 'أجهزة'} PS4 (الافتراضي 4)', style: T.small),
        ]);
      case 2:
        return Column(children: [
          PHField(controller: _shop, label: 'اسم المحل', icon: Icons.storefront_rounded),
          const SizedBox(height: 14),
          PHField(controller: _price, label: 'سعر الساعة الفردي (ج.م)', icon: Icons.payments_rounded, number: true),
        ]);
      default:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الكود المتغيّر — يُعرض مرة واحدة فقط', style: T.label),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: C.cyan.withOpacity(.4)),
            ),
            child: Row(children: [
              Expanded(
                child: SelectableText(
                  _variableCode ?? '',
                  key: const Key('setup-variable-recovery-code'),
                  textAlign: TextAlign.center,
                  style: T.num(17, w: FontWeight.w800),
                ),
              ),
              IconBtn(Icons.copy_rounded, tooltip: 'نسخ الكود', onTap: () async {
                await Clipboard.setData(ClipboardData(text: _variableCode ?? ''));
                if (context.mounted) toast(context, 'تم نسخ الكود');
              }),
            ]),
          ),
          const SizedBox(height: 8),
          Text('يُستخدم مرة واحدة ثم يُستبدل بكود جديد — احفظه في مكان آمن.', style: T.tiny),
          const SizedBox(height: 16),
          PHField(controller: _mainCode, label: 'الكود الرئيسي (اختياري — تكتبه أنت)',
              hint: '8 أحرف أو أرقام على الأقل', icon: Icons.vpn_key_rounded),
          const SizedBox(height: 8),
          Text('يبقى صالحًا بعد كل استخدام. اتركه فارغًا إن لم ترد كودًا رئيسيًا الآن.', style: T.tiny),
        ]);
    }
  }
}
