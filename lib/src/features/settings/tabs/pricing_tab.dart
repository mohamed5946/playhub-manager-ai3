import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/gradient_button.dart';
import '../../../core/widgets/staggered_list.dart';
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
  final TextEditingController _multiRate = TextEditingController();
  final TextEditingController _minMinutes = TextEditingController();
  final TextEditingController _minAmount = TextEditingController();
  final TextEditingController _vipMultiplier = TextEditingController();

  RoundingMode _rounding = RoundingMode.perMinute;

  bool _loaded = false;

  String? _message;
  String? _error;

  @override
  void dispose() {
    _rate.dispose();
    _multiRate.dispose();
    _minMinutes.dispose();
    _minAmount.dispose();
    _vipMultiplier.dispose();
    super.dispose();
  }

  void _fill(PricingConfig config) {
    if (_loaded) {
      return;
    }
    _loaded = true;
    _rate.text = Money.number(config.baseHourlyRate);
    _multiRate.text = Money.number(config.multiHourlyRate);
    _minMinutes.text = config.minMinutes.toString();
    _minAmount.text = Money.number(config.minAmount);
    _vipMultiplier.text = config.vipMultiplier.toString();
    _rounding = config.roundingMode;
  }

  Future<void> _save() async {
    final current = await ref.read(settingsRepositoryProvider).loadPricing();
    final baseRate = Money.parsePiasters(_rate.text);
    final multiRate = Money.parsePiasters(_multiRate.text);
    final minAmount = Money.parsePiasters(_minAmount.text);
    final minMinutes = int.tryParse(_minMinutes.text.trim());
    final multiplier = _parseRatio(_vipMultiplier.text);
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
      fail('السعر الفردي غير صالح — أدخل مبلغًا أكبر من صفر');
      return;
    }
    if (multiRate == null || multiRate <= 0) {
      fail('سعر اللعب الجماعي غير صالح — أدخل مبلغًا أكبر من صفر');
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
    await ref.read(settingsRepositoryProvider).savePricing(
          current.copyWith(
            baseHourlyRate: baseRate,
            multiHourlyRate: multiRate,
            roundingMode: _rounding,
            minMinutes: minMinutes,
            minAmount: minAmount,
            vipMultiplier: multiplier,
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
              'السعر الفردي: ${Money.format(baseRate)} / ساعة — المالتي: ${Money.format(multiRate)} / ساعة — التقريب: ${_rounding.label}',
          beforeJson: <String, Object?>{
            'base_hourly_rate_piasters': current.baseHourlyRate,
            'multi_hourly_rate_piasters': current.multiHourlyRate,
            'rounding_mode': current.roundingMode.name,
            'min_minutes': current.minMinutes,
            'min_amount_piasters': current.minAmount,
            'vip_multiplier': current.vipMultiplier,
          },
          afterJson: <String, Object?>{
            'base_hourly_rate_piasters': baseRate,
            'multi_hourly_rate_piasters': multiRate,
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
                    'أسعار اللعب',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'سعر الساعة للجلسة كاملة — فردي للاعب واحد، ومالتي لأكثر من لاعب. الوحدة ممكن يكون لها سعرها الخاص.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _rate,
                    label: 'سعر الساعة فردي (EGP)',
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _multiRate,
                    label: 'سعر الساعة مالتي (EGP)',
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
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                GradientButton(
                  compact: true,
                  onPressed: _save,
                  icon: Icons.save_outlined,
                  child: const Text('حفظ قواعد التسعير'),
                ),
              ],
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
