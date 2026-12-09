import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../data/audit.dart';
import '../../data/settings.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX;
import 'settings_widgets.dart';

/// تبويب «أسعار اللعب»: السعر الفردي الأساسي، اللعب الجماعي، التقريب، الذروة (القسم 7.3)
class PricingTab extends StatefulWidget {
  const PricingTab({super.key});
  @override
  State<PricingTab> createState() => _PricingTabState();
}

class _PricingTabState extends State<PricingTab> {
  Future<void> _set(String k, String v) async {
    final before = Settings.get(k);
    await Settings.set(k, v);
    await Audit.log('تعديل إعدادات: أسعار اللعب', entity: 'settings', before: {k: before}, after: {k: v});
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SettingsSection(
        title: 'السعر الفردي الأساسي',
        subtitle: 'سعر الساعة للاعب واحد — مرجع كل الأسعار. يرثه أي جهاز لم يُحدَّد له سعر خاص.',
        child: const SettingsForm(auditName: 'السعر الفردي', fields: [SettingSpec('base_hourly', 'سعر الساعة الفردي (ج.م)')]),
      ),
      SettingsSection(
        title: 'اللعب الجماعي',
        subtitle: 'زيادة على السعر الفردي عند وجود أكثر من لاعب',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChipX('بدون زيادة', selected: Settings.get('group_mode') == 'none', onTap: () => _set('group_mode', 'none')),
            ChoiceChipX('مبلغ ثابت لكل لاعب إضافي', selected: Settings.get('group_mode') == 'fixed', onTap: () => _set('group_mode', 'fixed')),
            ChoiceChipX('نسبة % لكل لاعب إضافي', selected: Settings.get('group_mode') == 'percent', onTap: () => _set('group_mode', 'percent')),
          ]),
          const SizedBox(height: 16),
          const SettingsForm(auditName: 'اللعب الجماعي', fields: [SettingSpec('group_value', 'القيمة (ج.م أو %)')]),
        ]),
      ),
      SettingsSection(
        title: 'سعر اللعب الجماعي (Multi)',
        subtitle: '1–2 لاعب = Single بالسعر الفردي، 3–4 لاعبين = Multi بهذا السعر. الحد الأقصى 4 لاعبين.',
        child: const SettingsForm(auditName: 'سعر Multi', fields: [SettingSpec('multi_hourly', 'سعر ساعة Multi (ج.م)')]),
      ),
      SettingsSection(
        title: 'سياسة الحساب',
        subtitle: 'المبلغ الأساسي = المدة بالدقائق ÷ 60 × سعر الساعة',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('التقريب', style: T.label),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceChipX('بالدقيقة', selected: Settings.get('rounding') == 'minute', onTap: () => _set('rounding', 'minute')),
            ChoiceChipX('لأقرب 5 دقائق', selected: Settings.get('rounding') == '5', onTap: () => _set('rounding', '5')),
            ChoiceChipX('لأقرب 15 دقيقة', selected: Settings.get('rounding') == '15', onTap: () => _set('rounding', '15')),
          ]),
          const SizedBox(height: 16),
          const SettingsForm(auditName: 'الحدود الدنيا', fields: [
            SettingSpec('min_minutes', 'حد أدنى لمدة الجلسة (دقائق)'),
            SettingSpec('min_amount', 'حد أدنى للمبلغ (ج.م)'),
          ]),
        ]),
      ),
      SettingsSection(
        title: 'سعر الذروة',
        subtitle: 'زيادة نسبة على السعر في فترة زمنية يحددها الأدمن',
        trailing: Checkbox(value: Settings.getB('peak_enabled'), activeColor: C.electric, onChanged: (v) async {
          await Settings.setB('peak_enabled', v ?? false);
          await Audit.log('تعديل إعدادات: سعر الذروة', entity: 'settings', after: {'enabled': v});
          setState(() {});
        }),
        child: const SettingsForm(auditName: 'سعر الذروة', fields: [
          SettingSpec('peak_from', 'من الساعة (0-23)'),
          SettingSpec('peak_to', 'إلى الساعة (0-23)'),
          SettingSpec('peak_extra_percent', 'نسبة الزيادة %'),
        ]),
      ),
      Text('تسري التغييرات على الجلسات الجديدة فقط؛ كل جلسة تحتفظ بسعرها وسياستها وقت البدء (Price Snapshot).', style: T.small),
    ]);
  }
}
