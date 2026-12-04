import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/staggered_list.dart';
import '../../../data/models/app_settings.dart';
import '../../../providers.dart';
import '../settings_providers.dart';
import '../../auth/auth_controller.dart';
import '../../../core/widgets/gradient_button.dart';

/// حقل للعرض فقط — لا يُعدَّل من هنا.
class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: Text(
        value,
        style: const TextStyle(color: AppColors.textPrimary, fontSize: 14.5),
      ),
    );
  }
}

/// تبويب بيانات المحل.
class ShopTab extends ConsumerStatefulWidget {
  const ShopTab({super.key});

  @override
  ConsumerState<ShopTab> createState() => _ShopTabState();
}

class _ShopTabState extends ConsumerState<ShopTab> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _prefix = TextEditingController();
  final TextEditingController _loyaltyPercent = TextEditingController();

  LoyaltyDiscountScope _loyaltyScope = LoyaltyDiscountScope.play;

  bool _loaded = false;

  String? _message;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _prefix.dispose();
    _loyaltyPercent.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final settings =
        await ref.read(settingsRepositoryProvider).loadAppSettings();
    final newName =
        _name.text.trim().isEmpty ? settings.shopName : _name.text.trim();
    final newPrefix = _prefix.text.trim().isEmpty
        ? settings.invoicePrefix
        : _prefix.text.trim();
    final loyaltyPercent = int.tryParse(_loyaltyPercent.text.trim());
    if (loyaltyPercent == null ||
        loyaltyPercent < 0 ||
        loyaltyPercent > 100) {
      if (mounted) {
        setState(() {
          _error = 'نسبة خصم الولاء غير صالحة — أدخل رقمًا من 0 إلى 100';
          _message = null;
        });
      }
      return;
    }
    await ref
        .read(settingsRepositoryProvider)
        .saveAppSettings(settings.copyWith(
          shopName: newName,
          invoicePrefix: newPrefix,
          loyaltyDiscountPercent: loyaltyPercent,
          loyaltyDiscountScope: _loyaltyScope,
        ));
    await ref.read(auditServiceProvider).record(
          action: 'تعديل بيانات المحل',
          actor: ref.read(authControllerProvider).valueOrNull?.user?.username ??
              '—',
          actorUserId:
              ref.read(authControllerProvider).valueOrNull?.user?.id,
          entityType: 'shop',
          details: '$newName — بادئة الفاتورة: $newPrefix'
              ' — خصم الولاء: $loyaltyPercent% (${_loyaltyScope.label})',
          beforeJson: <String, Object?>{
            'shop_name': settings.shopName,
            'invoice_prefix': settings.invoicePrefix,
            'loyalty_discount_percent': settings.loyaltyDiscountPercent,
            'loyalty_discount_scope': settings.loyaltyDiscountScope.key,
          },
          afterJson: <String, Object?>{
            'shop_name': newName,
            'invoice_prefix': newPrefix,
            'loyalty_discount_percent': loyaltyPercent,
            'loyalty_discount_scope': _loyaltyScope.key,
          },
        );
    if (mounted) {
      setState(() {
        _message = 'تم حفظ بيانات المحل';
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);

    return AppBackground(
      child: settings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text(error.toString())),
        data: (data) {
          if (!_loaded) {
            _loaded = true;
            _name.text = data.shopName;
            _prefix.text = data.invoicePrefix;
            _loyaltyPercent.text = data.loyaltyDiscountPercent.toString();
            _loyaltyScope = data.loyaltyDiscountScope;
          }
          final sections = <Widget>[
            GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AppTextField(
                    controller: _name,
                    label: 'اسم المحل',
                    hint: 'مثال: PlayHub Downtown',
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _prefix,
                    label: 'بادئة رقم الفاتورة',
                    hint: 'مثال: INV',
                  ),
                  const SizedBox(height: 14),
                  const _ReadOnlyField(
                    label: 'العملة',
                    value: 'جنيه مصري (EGP)',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'العملة ثابتة بالجنيه المصري في كل الشاشات والفواتير.',
                    style: TextStyle(
                      color: AppColors.textDisabled,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GlassCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Text(
                    'برنامج الولاء',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'خصم تلقائي لجلسات العملاء المسجّلين بجوالهم. 0% تعني البرنامج مغلق. الخصم على مبلغ اللعب (السعر الأساسي + الوقت الإضافي المحصَّل) — الطلبات لا تُخصم إلا في نطاق الإجمالي.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _loyaltyPercent,
                    label: 'نسبة خصم الولاء (%)',
                    hint: '0',
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<LoyaltyDiscountScope>(
                    value: _loyaltyScope,
                    dropdownColor: AppColors.surfaceElevated,
                    decoration: const InputDecoration(
                      labelText: 'نطاق خصم الولاء',
                    ),
                    items: <DropdownMenuItem<LoyaltyDiscountScope>>[
                      for (final scope in LoyaltyDiscountScope.values)
                        DropdownMenuItem<LoyaltyDiscountScope>(
                          value: scope,
                          child: Text(scope.label),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _loyaltyScope = value);
                      }
                    },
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
                  child: const Text('حفظ'),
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
            const SizedBox(height: 18),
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
