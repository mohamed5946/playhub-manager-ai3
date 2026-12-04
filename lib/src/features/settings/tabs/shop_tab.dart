import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/glass_card.dart';
import '../../../core/widgets/staggered_list.dart';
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

  bool _loaded = false;

  String? _message;

  @override
  void dispose() {
    _name.dispose();
    _prefix.dispose();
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
    await ref
        .read(settingsRepositoryProvider)
        .saveAppSettings(settings.copyWith(
          shopName: newName,
          invoicePrefix: newPrefix,
        ));
    await ref.read(auditServiceProvider).record(
          action: 'تعديل بيانات المحل',
          actor: ref.read(authControllerProvider).valueOrNull?.user?.username ??
              '—',
          actorUserId:
              ref.read(authControllerProvider).valueOrNull?.user?.id,
          entityType: 'shop',
          details: '$newName — بادئة الفاتورة: $newPrefix',
          beforeJson: <String, Object?>{
            'shop_name': settings.shopName,
            'invoice_prefix': settings.invoicePrefix,
          },
          afterJson: <String, Object?>{
            'shop_name': newName,
            'invoice_prefix': newPrefix,
          },
        );
    if (mounted) {
      setState(() => _message = 'تم حفظ بيانات المحل');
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
            const SizedBox(height: 18),
            const GlassCard(
              padding: EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  Icon(Icons.info_outline, size: 17, color: AppColors.accent),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'كل البيانات محفوظة في ملف SQLite واحد على جهاز المحل، ولا يحتاج البرنامج إنترنت في أي خطوة.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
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
