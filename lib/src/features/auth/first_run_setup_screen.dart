import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/app_logo.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/password_field.dart';
import '../../core/widgets/staggered_entrance.dart';
import '../../data/services/recovery_service.dart';
import 'auth_controller.dart';

/// الإعداد الأولي: إنشاء باسورد الأدمن، تحديد عدد الـ Partitions،
/// وإنشاء حساب المالك، ثم أكواد استعادة كلمة مرور المالك.
class FirstRunSetupScreen extends ConsumerStatefulWidget {
  const FirstRunSetupScreen({super.key});

  @override
  ConsumerState<FirstRunSetupScreen> createState() =>
      _FirstRunSetupScreenState();
}

class _FirstRunSetupScreenState extends ConsumerState<FirstRunSetupScreen> {
  int _direction = 1;
  final TextEditingController _adminPassword = TextEditingController();
  final TextEditingController _adminConfirmation = TextEditingController();
  final TextEditingController _ownerUsername = TextEditingController();
  final TextEditingController _ownerPassword = TextEditingController();
  final TextEditingController _ownerConfirmation = TextEditingController();
  final TextEditingController _hourlyRate = TextEditingController();
  final TextEditingController _mainRecoveryCode = TextEditingController();

  int _step = 0;
  int _partitionCount = AppConstants.defaultPartitionCount;
  bool _submitting = false;
  String? _error;

  /// الكود المتغيّر للاستعادة — يُولَّد مرة واحدة عند دخول الخطوة
  /// الأخيرة، ويُعرض فيها فقط؛ بصمته فقط هي ما يُحفظ عند الإنهاء.
  String? _variableCode;

  static const List<String> _titles = <String>[
    'إنشاء باسورد الأدمن',
    'عدد الـ Partitions وسعر الساعة',
    'حساب المالك',
    'أكواد استعادة كلمة المرور',
  ];

  static const List<String> _subtitles = <String>[
    'باسورد الأدمن هو مفتاح الإعدادات فقط — يفتح التسعير وتعريف الأجهزة. لا يوجد باسورد مدمج في البرنامج.',
    'كل Partition غرفة بها جهاز PlayStation واحد. العدد الذي تختاره هو عدد الأجهزة التي يبدأ بها الشغل.',
    'حساب المالك يدير كل شيء: الإعدادات والمنتجات والأسعار والأجهزة والموظفين.',
    'لو نسيت كلمة مرور المالك، هذان الكودان هما طريق الاستعادة الوحيد من داخل البرنامج — احفظهما الآن.',
  ];

  @override
  void dispose() {
    _adminPassword.dispose();
    _adminConfirmation.dispose();
    _ownerUsername.dispose();
    _ownerPassword.dispose();
    _ownerConfirmation.dispose();
    _hourlyRate.dispose();
    _mainRecoveryCode.dispose();
    super.dispose();
  }

  void _next() {
    if (_step == 0) {
      if (_adminPassword.text != _adminConfirmation.text) {
        setState(() => _error = 'كلمتا مرور الأدمن غير متطابقتين');
        return;
      }
      if (_adminPassword.text.length < AppConstants.minPasswordLength) {
        setState(() => _error =
            'باسورد الأدمن يجب ألا يقل عن ${AppConstants.minPasswordLength} أحرف');
        return;
      }
    }
    if (_step == 1) {
      final rate = Money.parsePiasters(_hourlyRate.text);
      if (rate == null || rate <= 0) {
        setState(() => _error = 'سعر الساعة غير صالح — أدخل مبلغًا أكبر من صفر');
        return;
      }
    }
    if (_step == 2) {
      if (_ownerUsername.text.trim().isEmpty) {
        setState(() => _error = 'اسم المستخدم مطلوب');
        return;
      }
      if (_ownerPassword.text != _ownerConfirmation.text) {
        setState(() => _error = 'كلمتا مرور المالك غير متطابقتين');
        return;
      }
      if (_ownerPassword.text.length < AppConstants.minPasswordLength) {
        setState(() => _error =
            'باسورد المالك يجب ألا يقل عن ${AppConstants.minPasswordLength} أحرف');
        return;
      }
      // دخول خطوة الأكواد يولّد الكود المتغيّر مرة واحدة — يُعرض
      // هنا فقط، ولن يظهر مرة أخرى بعد الإنهاء.
      _variableCode ??= RecoveryService.generateVariableCode();
    }
    if (_step == 3) {
      final main = _mainRecoveryCode.text.trim();
      if (main.isNotEmpty &&
          RecoveryService.normalizeCode(main).length <
              RecoveryService.minMainCodeLength) {
        setState(() => _error =
            'الكود الرئيسي يجب ألا يقل عن ${RecoveryService.minMainCodeLength} أحرف أو أرقام');
        return;
      }
    }
    setState(() => _error = null);
    if (_step < 3) {
      setState(() {
        _step++;
        _direction = 1;
      });
    } else {
      _finish();
    }
  }

  Future<void> _finish() async {
    final rate = Money.parsePiasters(_hourlyRate.text);
    if (rate == null || rate <= 0) {
      setState(() => _error = 'سعر الساعة غير صالح — أدخل مبلغًا أكبر من صفر');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final result =
        await ref.read(authControllerProvider.notifier).completeSetup(
              adminPassword: _adminPassword.text,
              adminPasswordConfirmation: _adminConfirmation.text,
              partitionCount: _partitionCount,
              baseHourlyRate: rate,
              ownerUsername: _ownerUsername.text,
              ownerPassword: _ownerPassword.text,
              ownerPasswordConfirmation: _ownerConfirmation.text,
              variableCode: _variableCode,
              mainRecoveryCode: _mainRecoveryCode.text.trim().isEmpty
                  ? null
                  : _mainRecoveryCode.text,
            );
    if (!mounted) {
      return;
    }
    setState(() => _submitting = false);
    if (!result.success) {
      setState(() => _error = result.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const StaggeredEntrance(
                      index: 0,
                      child: Column(
                        children: <Widget>[
                          AppLogo(size: 66),
                          SizedBox(height: 16),
                          Text(
                            'الإعداد الأول للبرنامج',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'أربع خطوات فقط، ثم يبدأ التشغيل',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    StaggeredEntrance(
                      index: 1,
                      child: _StepIndicator(step: _step, total: 4),
                    ),
                    const SizedBox(height: 18),
                    StaggeredEntrance(
                      index: 2,
                      child: GlassCard(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Text(
                              _titles[_step],
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _subtitles[_step],
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                                height: 1.6,
                              ),
                            ),
                            const SizedBox(height: 20),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 320),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeIn,
                              transitionBuilder: (
                                Widget child,
                                Animation<double> animation,
                              ) {
                                final begin = Offset(_direction * 0.12, 0);
                                return SlideTransition(
                                  position: Tween<Offset>(
                                    begin: begin,
                                    end: Offset.zero,
                                  ).animate(animation),
                                  child: FadeTransition(
                                    opacity: animation,
                                    child: child,
                                  ),
                                );
                              },
                              child: KeyedSubtree(
                                key: ValueKey<int>(_step),
                                child: _currentStep(),
                              ),
                            ),
                            if (_error != null) ...<Widget>[
                              const SizedBox(height: 10),
                              Text(
                                _error!,
                                style: const TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            Row(
                              children: <Widget>[
                                if (_step > 0)
                                  OutlinedButton.icon(
                                    onPressed: _submitting
                                        ? null
                                        : () => setState(() {
                                              _step--;
                                              _direction = -1;
                                            }),
                                    icon: const Icon(Icons.arrow_forward,
                                        size: 18),
                                    label: const Text('السابق'),
                                  ),
                                const Spacer(),
                                FilledButton.icon(
                                  onPressed: _submitting ? null : _next,
                                  icon: _submitting
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Icon(
                                          _step == 3
                                              ? Icons.check_circle_outline
                                              : Icons.arrow_back,
                                          size: 18,
                                        ),
                                  label: Text(
                                      _step == 3 ? 'إنهاء الإعداد' : 'التالي'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// محتوى الخطوة الحالية.
  Widget _currentStep() {
    switch (_step) {
      case 1:
        return _devicesStep();
      case 2:
        return _ownerStep();
      case 3:
        return _recoveryStep();
      default:
        return _adminStep();
    }
  }

  Widget _adminStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        PasswordField(
          controller: _adminPassword,
          label: 'باسورد الأدمن',
          autofocus: true,
        ),
        const SizedBox(height: 14),
        PasswordField(
          controller: _adminConfirmation,
          label: 'تأكيد باسورد الأدمن',
        ),
      ],
    );
  }

  Widget _devicesStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text(
          'عدد الـ Partitions التي يبدأ بها المحل',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    IconButton(
                      onPressed: _partitionCount > 1
                          ? () => setState(() => _partitionCount--)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline),
                      color: AppColors.accent,
                    ),
                    Text(
                      '$_partitionCount',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _partitionCount++),
                      icon: const Icon(Icons.add_circle_outline),
                      color: AppColors.accent,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'الافتراضي 4 Partitions = 4 غرف = 4 أجهزة PlayStation. يمكنك تغييره أو إضافة أجهزة أخرى لاحقًا من الإعدادات.',
          style: TextStyle(
            color: AppColors.textDisabled,
            fontSize: 12.5,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 16),
        AppTextField(
          controller: _hourlyRate,
          label: 'سعر ساعة اللعب الفردي (EGP)',
          hint: 'مثال: 30',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
      ],
    );
  }

  Widget _ownerStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppTextField(
          controller: _ownerUsername,
          label: 'اسم مستخدم المالك',
          hint: 'مثال: Mohamed',
          icon: Icons.person_outline,
        ),
        const SizedBox(height: 14),
        PasswordField(
          controller: _ownerPassword,
          label: 'كلمة مرور المالك',
        ),
        const SizedBox(height: 14),
        const SizedBox(height: 12),
        const Text(
          'احتفظ بكلمة مرور المالك في مكان آمن. ولو نُسيت، فالخطوة التالية '
          'تعطيك كودي استعادة — احفظهما، فهما طريق الاستعادة الوحيد.',
          style: TextStyle(
            color: AppColors.warning,
            fontSize: 12.5,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 14),
        PasswordField(
          controller: _ownerConfirmation,
          label: 'تأكيد كلمة مرور المالك',
        ),
      ],
    );
  }

  /// خطوة أكواد الاستعادة — الكود المتغيّر يُعرض مرة واحدة فقط.
  Widget _recoveryStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const Text(
          'الكود المتغيّر — احفظه الآن، لن يظهر مرة أخرى:',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.accent),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: SelectableText(
                  _variableCode ?? '',
                  key: const Key('variable-recovery-code'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              // GestureDetector (لا IconButton) حتى لا يدخل زر النسخ
              // في ترتيب Tab — الترتيب: حقل الكود الرئيسي ثم السابق ثم إنهاء.
              GestureDetector(
                onTap: () async {
                  await Clipboard.setData(
                    ClipboardData(text: _variableCode ?? ''),
                  );
                  if (mounted) {
                    showToast(context, 'تم نسخ الكود',
                        type: AppToastType.success);
                  }
                },
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.copy_outlined,
                      size: 19, color: AppColors.accent),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'هذا الكود يُستخدم مرة واحدة فقط لاستعادة كلمة مرور المالك، '
          'ثم يموت ويُصدر البرنامج كودًا جديدًا يُعرض مرة واحدة.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 16),
        PasswordField(
          controller: _mainRecoveryCode,
          label: 'الكود الرئيسي للاستعادة (اختياري)',
        ),
        const SizedBox(height: 8),
        const Text(
          'كود تكتبه أنت بنفسك ويبقى صالحًا بعد كل استخدام — ويمكن تعيينه '
          'أو تغييره لاحقًا من الإعدادات ← الأمان. 8 أحرف أو أرقام على الأقل.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.step, required this.total});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (var index = 0; index < total; index++)
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              height: 4,
              margin: EdgeInsets.only(left: index == 0 ? 0 : 6),
              decoration: BoxDecoration(
                color:
                    index <= step ? AppColors.accent : AppColors.surfaceHighest,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ],
    );
  }
}
