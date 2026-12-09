import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../data/settings.dart';

class SettingsSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? trailing;
  const SettingsSection({super.key, required this.title, this.subtitle, required this.child, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Glass(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: T.h3),
                  if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(subtitle!, style: T.small)),
                ]),
              ),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 18),
            child,
          ]),
        ),
      );
}

/// مجموعة حقول إعدادات تُحفظ دفعة واحدة مع تسجيل القيم قبل/بعد في سجل التدقيق.
class SettingsForm extends StatefulWidget {
  final List<SettingSpec> fields;
  final String auditName;
  final VoidCallback? onSaved;
  const SettingsForm({super.key, required this.fields, required this.auditName, this.onSaved});
  @override
  State<SettingsForm> createState() => _SettingsFormState();
}

class SettingSpec {
  final String key;
  final String label;
  final bool number;
  const SettingSpec(this.key, this.label, {this.number = true});
}

class _SettingsFormState extends State<SettingsForm> {
  late final Map<String, TextEditingController> _c = {
    for (final f in widget.fields) f.key: TextEditingController(text: Settings.get(f.key)),
  };

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final before = <String, String>{};
    final after = <String, String>{};
    for (final f in widget.fields) {
      final v = _c[f.key]!.text.trim();
      if (Settings.get(f.key) != v) {
        before[f.key] = Settings.get(f.key);
        after[f.key] = v;
        await Settings.set(f.key, v);
      }
    }
    if (after.isNotEmpty) await Audit.log('تعديل إعدادات: ${widget.auditName}', entity: 'settings', before: before, after: after);
    if (mounted) toast(context, after.isEmpty ? 'لا توجد تغييرات' : 'تم حفظ الإعدادات');
    widget.onSaved?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 14, runSpacing: 14, children: [
        for (final f in widget.fields)
          SizedBox(width: 260, child: PHField(controller: _c[f.key], label: f.label, number: f.number)),
      ]),
      const SizedBox(height: 18),
      PHButton('حفظ', icon: Icons.check_rounded, onTap: _save),
    ]);
  }
}
