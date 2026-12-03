import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/staggered_list.dart';
import '../../../data/models/group_play_mode.dart';
import '../../../data/models/pricing_config.dart';
import '../../../data/models/rounding_mode.dart';
import '../../../providers.dart';
import '../../auth/auth_controller.dart';
import '../pricing_controller.dart';

/// معامل نسبي أو نسبة — ليس مبلغًا، لذلك لا يُقرأ كقروش.
double _parseRatio(String text) {
  final cleaned = text.replaceAll(',', '.').trim();
  return double.tryParse(cleaned) ?? 0;
}

/// تبويب أسعار اللعب — السعر الفردي الأساسي وقواعد اللعب الجماعي.
class PricingTab extends ConsumerStatefulWidget {
  const PricingTab({super.key});

  @override
  ConsumerState<PricingTab> createState() => _PricingTabState();
}

class _PricingTabState extends ConsumerState<PricingTab> {
  final TextEditingController _rate = TextEditingController();
  final TextEditingController _minMinutes = TextEditingController();
  final TextEditingController _minAmount = TextEditingController();
  final TextEditingController _vipMultiplier = TextEditingController();
  final TextEditingController _groupAmount = TextEditingController();
  final TextEditingController _groupPercent = TextEditingController();
  final TextEditingController _groupRate = TextEditingController();

  RoundingMode _rounding = RoundingMode.exact;

  GroupPlayMode _groupMode = GroupPlayMode.none;

  bool _loaded = false;

  String? _message;
  String? _error;

  @override
  void dispose() {
    _rate.dispose();
    _minMinutes.dispose();
    _minAmount.dispose();
    _vipMultiplier.dispose();
    _groupAmount.dispose();
    _groupPercent.dispose();
    _groupRate.dispose();
    super.dispose();
  }

  void _fill(PricingConfig config) {
    if (_loaded) {
      return;
    }
    _loaded = true;
    _rate.text = Money.number(config.baseHourlyRate);
    _minMinutes.text = config.minMinutes.toString();
    _minAmount.text = Money.number(config.minAmount);
    _vipMultiplier.text = config.vipMultiplier.toString();
    _groupAmount.text = Money.number(config.groupPlayAmount);
    _groupPercent.text = config.groupPlayPercent.toString();
    _groupRate.text = Money.number(config.groupPlayHourlyRate);
    _rounding = config.roundingMode;
    _groupMode = config.groupPlayMode;
  }

  Future<void> _save() async {
    final current = await ref.read(settingsRepositoryProvider).loadPricing();
    final baseRate = Money.parsePiasters(_rate.text);
    final minAmount = Money.parsePiasters(_minAmount.text);
    final groupAmount = Money.parsePiasters(_groupAmount.text);
    final groupRate = Money.parsePiasters(_groupRate.text);
    final minMinutes = int.tryParse(_minMinutes.text.trim());
    final multiplier = _parseRatio(_vipMultiplier.text);
    final groupPercent = _parseRatio(_groupPercent.text);
    // القيم غير الصالحة تُرفض برسالة بدل الحفظ الصامت بالقيمة القديمة (W-12).
    // كل فحص يرجع مباشرة حتى تُرفع القيمة المفحوصة إلى غير-nullable.
    void fail(String message) {
      if (mounted) {
        setState(() {
          _error = message;
          _message = null;
        });
      }
    }
    if (baseRate == null || baseRate <= 0) {
      fail('السعر الأساسي غير صالح — أدخل مبلغًا أكبر من صفر');
      return;
    }
    if (minMinutes == null || minMinutes < 0) {
      fail('أقل مدة غير صالحة');
      return;
    }
    if (minAmount == null || minAmount < 0) {
      fail('الحد الأدنى للمبلغ غير صالح');
      return;
    }
    if (multiplier <= 0) {
      fail('معامل VIP يجب أن يكون أكبر من صفر');
      return;
    }
    if (groupAmount == null || groupAmount < 0) {
      fail('المبلغ الإضافي الجماعي غير صالح');
      return;
    }
    if (groupPercent < 0) {
      fail('النسبة الجماعية غير صالحة');
      return;
    }
    if (groupRate == null || groupRate < 0) {
      fail('سعر الساعة الجماعي غير صالح');
      return;
    }
    await ref.read(settingsRepositoryProvider).savePricing(
          current.copyWith(
            baseHourlyRate: baseRate,
            roundingMode: _rounding,
            minMinutes: minMinutes,
            minAmount: minAmount,
            vipMultiplier: multiplier,
            groupPlayMode: _groupMode,
            groupPlayAmount: groupAmount,
            groupPlayPercent: groupPercent,
            groupPlayHourlyRate: groupRate,
          ),
        );
    await ref.read(auditServiceProvider).record(
          action: 'تعديل أسعار اللعب',
          actor: ref.read(authControllerProvider).valueOrNull?.user?.username ??
              '—',
          actorUserId:
              ref.read(authControllerProvider).valueOrNull?.user?.id,
          entityType: 'pricing',
          details:
              'السعر الأساسي: ${Money.format(baseRate)} / ساعة — التقريب: ${_rounding.label}',
          beforeJson: <String, Object?>{
            'base_hourly_rate_piasters': current.baseHourlyRate,
            'rounding_mode': current.roundingMode.name,
            'min_minutes': current.minMinutes,
            'min_amount_piasters': current.minAmount,
            'vip_multiplier': current.vipMultiplier,
          },
          afterJson: <String, Object?>{
            'base_hourly_rate_piasters': baseRate,
            'rounding_mode': _rounding.name,
            'min_minutes': minMinutes,
            'min_amount_piasters': minAmount,
            'vip_multiplier': multiplier,
          },
        );
    if (mounted) {
      setState(() {
        _message = 'تم حفظ قواعد التسعير — تطبق على الجلسات الجديدة فقط.';
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(pricingConfigProvider);

    return AppBackground(
      child: config.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text(error.toString())),
        data: (data) {
          _fill(data);
          final sections = <Widget>[
            GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    'السعر الفردي الأساسي',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'سعر الساعة للاعب واحد. كل الأسعار الأخرى تُبنى منه، والوحدة ممكن يكون لها سعرها الخاص.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _rate,
                    label: 'سعر الساعة (EGP)',
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<RoundingMode>(
                    value: _rounding,
                    dropdownColor: AppColors.surfaceElevated,
                    decoration: const InputDecoration(
                      labelText: 'سياسة التقريب',
                    ),
                    items: <DropdownMenuItem<RoundingMode>>[
                      for (final mode in RoundingMode.values)
                        DropdownMenuItem<RoundingMode>(
                          value: mode,
                          child: Text(mode.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _rounding = value);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: AppTextField(
                          controller: _minMinutes,
                          label: 'أقل مدة (دقيقة)',
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppTextField(
                          controller: _minAmount,
                          label: 'أقل مبلغ (EGP)',
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    'قواعد اللعب الجماعي',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<GroupPlayMode>(
                    value: _groupMode,
                    dropdownColor: AppColors.surfaceElevated,
                    decoration: const InputDecoration(
                      labelText: 'قاعدة اللاعب الإضافي',
                    ),
                    items: <DropdownMenuItem<GroupPlayMode>>[
                      for (final mode in GroupPlayMode.values)
                        DropdownMenuItem<GroupPlayMode>(
                          value: mode,
                          child: Text(mode.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _groupMode = value);
                      }
                    },
                  ),
                  if (_groupMode != GroupPlayMode.none) ...<Widget>[
                    const SizedBox(height: 14),
                    if (_groupMode == GroupPlayMode.fixedAmount)
                      AppTextField(
                        controller: _groupAmount,
                        label: 'مبلغ إضافي لكل لاعب (EGP/ساعة)',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    if (_groupMode == GroupPlayMode.percent)
                      AppTextField(
                        controller: _groupPercent,
                        label: 'نسبة إضافية لكل لاعب (٪)',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    if (_groupMode == GroupPlayMode.independentRate)
                      AppTextField(
                        controller: _groupRate,
                        label: 'سعر ساعة مستقل لكل لاعب (EGP)',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                  ],
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _vipMultiplier,
                    label: 'معامل سعر VIP',
                    hint: 'مثال: 1.5',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save_outlined, size: 19),
              label: const Text('حفظ قواعد التسعير'),
            ),
            if (_message != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _message!,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(color: AppColors.success, fontSize: 12.5),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(color: AppColors.danger, fontSize: 12.5),
              ),
            ],
          ];

          return StaggeredListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
            itemCount: sections.length,
            itemBuilder: (context, index) => sections[index],
          );
        },
      ),
    );
  }
}
