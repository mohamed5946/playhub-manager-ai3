import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/anim.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../services/auth_service.dart';
import '../../services/recovery_crypto_service.dart';
import '../../data/audit.dart';
import '../settings/settings_widgets.dart';

/// صفحة Developer المستقلة — بره الإعدادات، ولا تُفتح إلا بكود
/// دعوة من بوابة وضع المطوّر (developer_gate.dart)، وتتقفل عند
/// الخروج منها. فيها لصق المفتاح العام لاستعادة كلمة مرور المالك
/// بالمفتاحين وتفعيله بباسورد الأدمن، وحالة التغطية، ونسخ نص
/// الاستعادة المشفر للمفكك — وده سبب وجودها بره الإعدادات: لو
/// الأدمن نسي الباسورد يقدر ينسخ النص ويفكه بالمفتاح الخاص.
/// الملصوق يُحفظ في إعدادات البرنامج المحلية ويقدّم على المفتاح
/// المضمّن الافتراضي، ومسحه يرجع للمضمّن. النسخ المشفرة القديمة
/// تفضل كما هي عند اللصق/الاستبدال/المسح.
class DeveloperScreen extends StatefulWidget {
  const DeveloperScreen({super.key});
  @override
  State<DeveloperScreen> createState() => _DeveloperScreenState();
}

class _DeveloperScreenState extends State<DeveloperScreen> {
  final _keyController = TextEditingController();
  String? _keyError;
  bool _busy = false;
  int _seq = 0;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() {
        _busy = false;
        _seq++;
      });
    }
  }

  Future<
      ({
        List<RecoveryCoverage> coverage,
        ({bool exists, String updatedAt}) legacy
      })> _load() async {
    final coverage = await RecoveryCryptoService.coverage();
    final legacy = await RecoveryCryptoService.legacyCopyInfo();
    return (coverage: coverage, legacy: legacy);
  }

  /// نافذة تأكيد باسورد أدمن: اختيار حساب أدمن (أو حساب مثبت)
  /// وإدخال باسورده. [onSubmit] يرجع رسالة خطأ تظهر في النافذة
  /// أو null عند النجاح فتُقفل. إلغاء = لا شيء يتغير.
  Future<bool> _askAdminPassword({
    required String title,
    required String subtitle,
    required String okLabel,
    required List<String> admins,
    String? fixedUsername,
    required Future<String?> Function(String username, String password)
        onSubmit,
  }) async {
    final ok = await showGlassDialog<bool>(
      context,
      builder: (_) => _AdminPasswordDialog(
        title: title,
        subtitle: subtitle,
        okLabel: okLabel,
        admins: admins,
        fixedUsername: fixedUsername,
        onSubmit: onSubmit,
      ),
    );
    return ok == true;
  }

  Future<void> _activate(List<String> admins) async {
    if (_busy) return;
    final parsed =
        RecoveryCryptoService.parsePublicKeyInput(_keyController.text);
    if (parsed.key == null) {
      setState(() => _keyError = parsed.error);
      return;
    }
    setState(() => _keyError = null);
    final pasted = RecoveryCryptoService.pastedPublicKeyBase64;
    if (pasted != null && pasted != parsed.key) {
      final sure = await confirmDialog(
        context,
        'استبدال المفتاح العام؟',
        'فيه مفتاح ملصوق شغال دلوقتي (${RecoveryCryptoService.fingerprint(pasted)}). '
            'الاستبدال بالمفتاح الجديد (${RecoveryCryptoService.fingerprint(parsed.key!)}) '
            'مش هيمسح النسخ المشفرة القديمة ولا هيعيد تشفيرها — هتفضل كما هي، '
            'والمفتاح الجديد يسري على النسخ اللي تتعمل من دلوقتي.',
        ok: 'استبدال',
      );
      if (!sure || !mounted) return;
    }
    setState(() => _busy = true);
    final ok = await _askAdminPassword(
      title: 'تفعيل المفتاح العام',
      subtitle: 'أكّد باسورد الأدمن الحالي مرة واحدة: المفتاح هيتفعّل '
          'وتتعمل نسخة مشفرة من باسورد الحساب ده فورًا، من غير تغيير الباسورد. '
          'باسورد غلط أو إلغاء = المفتاح مش هيتفعّل ومفيش حاجة هتتغير.',
      okLabel: 'تفعيل وتغطية حسابي',
      admins: admins,
      onSubmit: (username, password) => AuthService.activateRecoveryPublicKey(
        keyInput: parsed.key!,
        username: username,
        password: password,
      ),
    );
    if (!mounted) return;
    if (ok) {
      _keyController.clear();
      toast(context, 'اتفعّل المفتاح العام واتعملت نسخة مشفرة لحسابك');
    }
    _refresh();
  }

  Future<void> _coverNow(RecoveryCoverage c, List<String> admins) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await _askAdminPassword(
      title: 'تغطية حساب ${c.username}',
      subtitle: 'أكّد باسورد الحساب الحالي: هتتعمل نسخة مشفرة منه '
          'بالمفتاح الفعّال فورًا، من غير تغيير الباسورد.',
      okLabel: 'تغطية دلوقتي',
      admins: admins,
      fixedUsername: c.username,
      onSubmit: (username, password) =>
          AuthService.coverUserNow(username: username, password: password),
    );
    if (!mounted) return;
    if (ok) toast(context, 'حساب ${c.username} بقى متغطي بالاستعادة');
    _refresh();
  }

  /// نسخ نص الاستعادة المشفر (PHR1…): الصفحة نفسها مفتوحة بكود
  /// الدعوة، فالنسخ من غير باسورد أدمن — لأن الغرض إن الأدمن لو
  /// نسي الباسورد ينسخ النص ويفكه بالمفتاح الخاص في المفكك.
  /// النص الكامل لا يظهر في القائمة، يُنسخ فقط.
  Future<void> _copyCiphertext({
    required String label,
    required Future<String?> Function() fetch,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ciphertext = await fetch();
    if (!mounted) return;
    if (ciphertext == null) {
      toast(context, 'لا توجد نسخة مشفرة محفوظة', error: true);
    } else {
      await Clipboard.setData(ClipboardData(text: ciphertext));
      await Audit.log('نسخ نص الاستعادة المشفر من صفحة Developer',
          entity: label);
      if (mounted)
        toast(
            context, 'اتنسخ نص الاستعادة المشفر — الصقه في برنامج فك التشفير');
    }
    _refresh();
  }

  Future<void> _clearPasted() async {
    if (_busy) return;
    final sure = await confirmDialog(
      context,
      'مسح المفتاح الملصوق؟',
      'البرنامج هيرجع للمفتاح العام المضمّن الافتراضي '
          '(${RecoveryCryptoService.fingerprint(RecoveryCryptoService.effectivePublicKeyBase64)} '
          'هو الفعّال دلوقتي من اللصق). النسخ المشفرة المحفوظة مش هتتمسح '
          'ولا هتتعاد — هتفضل كما هي، والتغطية بالمضمّن تتعمل عند أول '
          'دخول ناجح أو بزر «تغطية دلوقتي».',
      ok: 'مسح والرجوع للمضمّن',
      danger: true,
    );
    if (!sure || !mounted) return;
    setState(() => _busy = true);
    await RecoveryCryptoService.clearPastedPublicKey();
    if (!mounted) return;
    toast(context, 'اتمسح المفتاح الملصوق — الفعّال دلوقتي هو المضمّن');
    _refresh();
  }

  String _dateOnly(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    return iso.split('T').first;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AuroraBackground(
        child: ScreenPad(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: PageHeader('Developer',
                    subtitle:
                        'وضع المطوّر مفتوح بكود الدعوة — يتقفل عند الخروج من الصفحة'),
              ),
              PHButton('قفل وضع المطوّر',
                  kind: BtnKind.soft,
                  icon: Icons.lock_rounded,
                  onTap: () => Navigator.of(context).pop()),
            ]),
            Expanded(
              child: SingleChildScrollView(child: _body()),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _body() {
    return FutureBuilder<
        ({
          List<RecoveryCoverage> coverage,
          ({bool exists, String updatedAt}) legacy
        })>(
      key: ValueKey(_seq),
      future: _load(),
      builder: (c, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final coverage = s.data!.coverage;
        final legacy = s.data!.legacy;
        final admins = [
          for (final x in coverage)
            if (x.active && x.role == Role.admin) x.username
        ];
        final coveredCount =
            coverage.where((x) => x.coveredByCurrentKey).length;
        final hasKey = RecoveryCryptoService.hasPublicKey;
        final usesPasted = RecoveryCryptoService.usesPastedPublicKey;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Staggered(
            index: 0,
            child: SettingsSection(
              title: 'الاستعادة بالمفتاحين',
              subtitle: 'نسخة مشفرة من باسورد كل مستخدم بالمفتاح العام، '
                  'تتفك بالمفتاح الخاص في برنامج فك التشفير المنفصل بس.',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusPill(
                            hasKey ? 'مفعّلة' : 'غير مفعّلة',
                            hasKey ? C.success : C.red,
                            icon: hasKey
                                ? Icons.key_rounded
                                : Icons.key_off_rounded,
                          ),
                          Text(
                            hasKey
                                ? 'المفتاح الفعّال: ${usesPasted ? 'ملصوق هنا' : 'المضمّن في البرنامج'} '
                                    '(${RecoveryCryptoService.fingerprint(RecoveryCryptoService.effectivePublicKeyBase64)})'
                                : 'لا يوجد مفتاح عام صالح — الصق مفتاحًا تحت.',
                            style: T.body,
                          ),
                        ]),
                    if (RecoveryCryptoService.pastedKeyIsInvalid) ...[
                      const SizedBox(height: 8),
                      Text(
                        'تنبيه: فيه قيمة محفوظة في الإعدادات مش مفتاح صالح، فالبرنامج شغال بالمضمّن. الصق مفتاحًا سليمًا أو امسح المحفوظ.',
                        style: T.small.copyWith(color: C.amber),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'المستخدمون المتغطون بالمفتاح الفعّال: $coveredCount من ${coverage.length}. '
                      'اللي لسه مش متغطي يتغطى تلقائيًا أول دخول ناجح بالباسورد أو عند تغيير الباسورد، أو دلوقتي بزر «تغطية دلوقتي».',
                      style: T.small.copyWith(color: C.text2),
                    ),
                  ]),
            ),
          ),
          Staggered(
            index: 1,
            child: SettingsSection(
              title: 'لصق مفتاح عام',
              subtitle:
                  'الصق المفتاح العام من برنامج فك التشفير (سطر PHR-PUBLIC-1 أو محتوى ملفه كله). '
                  'المفتاح الخاص لا يتلصق هنا أبدًا. التفعيل بيطلب باسورد الأدمن مرة واحدة '
                  'عشان يعمل النسخة المشفرة فورًا.',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PHField(
                      controller: _keyController,
                      label: 'المفتاح العام (Base64 — 32 بايت X25519)',
                      hint: 'PHR-PUBLIC-1:…',
                      icon: Icons.key_rounded,
                      maxLines: 3,
                      textDirection: TextDirection.ltr,
                      errorText: _keyError,
                      onChanged: (_) {
                        if (_keyError != null) setState(() => _keyError = null);
                      },
                    ),
                    const SizedBox(height: 16),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      PHButton('تفعيل المفتاح',
                          icon: Icons.check_rounded,
                          onTap: _busy ? null : () => _activate(admins)),
                      if (usesPasted ||
                          RecoveryCryptoService.pastedKeyIsInvalid)
                        PHButton('مسح الملصوق والرجوع للمضمّن',
                            kind: BtnKind.danger,
                            icon: Icons.delete_outline_rounded,
                            onTap: _busy ? null : _clearPasted),
                    ]),
                  ]),
            ),
          ),
          Staggered(
            index: 2,
            child: SettingsSection(
              title: 'تغطية كل المستخدمين',
              subtitle:
                  'مين متغطي بالمفتاح الفعّال ومين لسه. النص المشفر الكامل مش بيظهر هنا — '
                  'زرار النسخ بينسخه عشان يتلصق في برنامج فك التشفير مع المفتاح الخاص. '
                  'كل المستخدمين ظاهرين هنا بحالتهم، واللي لسه مش متغطي يتغطى أول دخول ناجح بالباسورد أو عند تغيير الباسورد.',
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (coverage.isEmpty)
                      Text('لا يوجد مستخدمون في قاعدة البيانات.',
                          style: T.small),
                    for (final x in coverage) ...[
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                        '${x.username} — ${Role.label(x.role)}${x.active ? '' : ' (موقوف)'}',
                                        style: T.body),
                                    Text(
                                      x.coveredByCurrentKey
                                          ? 'متغطي بالمفتاح الفعّال${x.updatedAt == null ? '' : ' — آخر نسخة ${_dateOnly(x.updatedAt)}'}'
                                          : x.hasCopy
                                              ? 'فيه نسخة بمفتاح سابق أو لكلمة سابقة — لسه مش متغطي بالمفتاح الفعّال؛ يتغطى أول دخول ناجح بالباسورد أو عند تغيير الباسورد'
                                              : 'لسه مش متغطي — مفيش نسخة مشفرة؛ يتغطى أول دخول ناجح بالباسورد أو عند تغيير الباسورد',
                                      style: T.small.copyWith(color: C.text2),
                                    ),
                                  ]),
                            ),
                            const SizedBox(width: 8),
                            StatusPill(
                              x.coveredByCurrentKey ? 'متغطي' : 'مش متغطي',
                              x.coveredByCurrentKey ? C.success : C.amber,
                              icon: x.coveredByCurrentKey
                                  ? Icons.verified_rounded
                                  : Icons.hourglass_empty_rounded,
                            ),
                          ]),
                      const SizedBox(height: 8),
                      Wrap(spacing: 10, runSpacing: 10, children: [
                        if (x.hasCopy)
                          PHButton('نسخ نص الاستعادة المشفر',
                              kind: BtnKind.soft,
                              icon: Icons.content_copy_rounded,
                              onTap: _busy
                                  ? null
                                  : () => _copyCiphertext(
                                        label: 'حساب ${x.username}',
                                        fetch: () => RecoveryCryptoService
                                            .ciphertextForUser(x.userId),
                                      )),
                        if (!x.coveredByCurrentKey)
                          PHButton('تغطية دلوقتي',
                              icon: Icons.shield_rounded,
                              onTap: _busy ? null : () => _coverNow(x, admins)),
                      ]),
                      const SizedBox(height: 16),
                    ],
                    if (legacy.exists) ...[
                      const Divider(color: C.line),
                      const SizedBox(height: 12),
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('نسخة محفوظة قديمة / مفتاح الإعدادات',
                                        style: T.body),
                                    Text(
                                      'نسخة مشفرة محفوظة قبل تتبع الحسابات${legacy.updatedAt.isEmpty ? '' : ' — آخر تحديث ${_dateOnly(legacy.updatedAt)}'}. '
                                      'تفضل كما هي لحد ما تتحدث بتغيير باسورد.',
                                      style: T.small.copyWith(color: C.text2),
                                    ),
                                  ]),
                            ),
                            const SizedBox(width: 8),
                            PHButton('نسخ نص الاستعادة المشفر',
                                kind: BtnKind.soft,
                                icon: Icons.content_copy_rounded,
                                onTap: _busy
                                    ? null
                                    : () => _copyCiphertext(
                                          label: 'النسخة القديمة',
                                          fetch: RecoveryCryptoService
                                              .legacyCiphertext,
                                        )),
                          ]),
                    ],
                  ]),
            ),
          ),
        ]);
      },
    );
  }
}

/// حوار تأكيد باسورد أدمن — الكنترولر يعيش ويموت مع الحوار.
class _AdminPasswordDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String okLabel;
  final List<String> admins;
  final String? fixedUsername;
  final Future<String?> Function(String username, String password) onSubmit;
  const _AdminPasswordDialog({
    required this.title,
    required this.subtitle,
    required this.okLabel,
    required this.admins,
    this.fixedUsername,
    required this.onSubmit,
  });
  @override
  State<_AdminPasswordDialog> createState() => _AdminPasswordDialogState();
}

class _AdminPasswordDialogState extends State<_AdminPasswordDialog> {
  final _pass = TextEditingController();
  String? _chosen;
  String? _err;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _chosen = widget.fixedUsername ??
        (widget.admins.isEmpty ? null : widget.admins.first);
  }

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    final error = await widget.onSubmit(_chosen ?? '', _pass.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _err = error;
      });
      _pass.clear();
    }
  }

  @override
  Widget build(BuildContext context) => DialogShell(
        title: widget.title,
        subtitle: widget.subtitle,
        width: 440,
        actions: [
          PHButton('إلغاء',
              kind: BtnKind.ghost,
              onTap: _busy ? null : () => Navigator.pop(context, false)),
          PHButton(widget.okLabel,
              icon: Icons.check_rounded, onTap: _busy ? null : _go),
        ],
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (widget.fixedUsername == null && widget.admins.isNotEmpty)
            PHDropdown<String>(
              label: 'حساب الأدمن',
              value: _chosen,
              items: [
                for (final a in widget.admins)
                  DropdownMenuItem<String>(value: a, child: Text(a)),
              ],
              onChanged: (v) => setState(() => _chosen = v),
            )
          else if (widget.fixedUsername != null)
            Text('الحساب: ${widget.fixedUsername}', style: T.body)
          else
            Text('لا توجد حسابات أدمن — يُستخدم مفتاح الإعدادات القديم',
                style: T.small),
          const SizedBox(height: 12),
          PHField(
            controller: _pass,
            label: widget.fixedUsername == null
                ? 'كلمة مرور الأدمن الحالية'
                : 'كلمة مرور الحساب الحالية',
            icon: Icons.admin_panel_settings_rounded,
            obscure: true,
            autofocus: true,
            errorText: _err,
            onSubmitted: (_) => _go(),
          ),
        ]),
      );
}
