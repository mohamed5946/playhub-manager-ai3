import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../services/backup_service.dart';
import '../settings/settings_widgets.dart';

/// النسخ الاحتياطي والاستعادة (القسم 13)
class BackupScreen extends ConsumerStatefulWidget {
  final bool embedded;
  const BackupScreen({super.key, this.embedded = false});
  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;
  final _dir = TextEditingController(text: Settings.get('backup_dir'));

  @override
  void dispose() {
    _dir.dispose();
    super.dispose();
  }

  Future<void> _backup() async {
    setState(() => _busy = true);
    final r = await BackupService.create(manual: true);
    if (!mounted) return;
    setState(() => _busy = false);
    bump(ref);
    toast(context, r.ok ? 'تم إنشاء النسخة والتحقق من سلامتها' : 'فشل النسخ: ${r.error}', error: !r.ok);
  }

  Future<void> _restore(File f) async {
    final ok = await confirmDialog(
      context,
      'استعادة نسخة',
      'سيتم استبدال كل البيانات الحالية ببيانات هذه النسخة (${p.basename(f.path)}). تُؤخذ نسخة أمان من الحالة الحالية أولًا.',
      ok: 'استعادة',
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy = true);
    final r = await BackupService.restore(f.path);
    if (!mounted) return;
    setState(() => _busy = false);
    bump(ref);
    toast(context, r.ok ? 'تمت الاستعادة. يُنصح بإعادة تشغيل البرنامج.' : 'فشلت الاستعادة: ${r.error}', error: !r.ok);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    final role = ref.watch(currentUserProvider)?.role ?? Role.cashier;
    final lastTs = int.tryParse(Settings.get('last_backup_ts')) ?? 0;
    final failed = Settings.get('last_backup_ok') == '0';
    final content = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SettingsSection(
        title: 'حالة النسخ الاحتياطي',
        trailing: PHButton(_busy ? 'جارٍ النسخ...' : 'نسخة يدوية الآن', icon: Icons.backup_rounded, onTap: _busy ? null : _backup),
        child: Row(children: [
          Icon(failed ? Icons.error_rounded : Icons.verified_rounded, color: failed ? C.red : C.green, size: 34),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(failed ? 'فشلت آخر محاولة نسخ' : (lastTs == 0 ? 'لم تُنشأ نسخة بعد' : 'آخر نسخة ناجحة: ${fmtDateTime(lastTs)}'), style: T.h3),
              Text('نسخة تلقائية يومية ${Settings.getB('auto_backup') ? 'مفعّلة' : 'متوقفة'} — يُحتفظ بآخر ${Settings.get('backup_keep')} نسخ', style: T.small),
            ]),
          ),
          Checkbox(value: Settings.getB('auto_backup'), activeColor: C.electric, onChanged: (v) async {
            await Settings.setB('auto_backup', v ?? false);
            setState(() {});
          }),
        ]),
      ),
      if (Perm.isAdmin(role))
        SettingsSection(
          title: 'مكان النسخ وعددها',
          subtitle: 'اكتب مسار قرص خارجي أو USB (مثال: E:\\PlayHubBackups). فارغ = مجلد المستندات.',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PHField(controller: _dir, label: 'مسار النسخ الاحتياطي', icon: Icons.folder_rounded),
            const SizedBox(height: 14),
            Row(children: [
              PHButton('حفظ المسار', icon: Icons.check_rounded, onTap: () async {
                final path = _dir.text.trim();
                try {
                  if (path.isNotEmpty) Directory(path).createSync(recursive: true);
                  await Settings.set('backup_dir', path);
                  await Audit.log('تعديل مكان النسخ الاحتياطي', entity: 'settings', after: {'dir': path});
                  if (mounted) toast(context, 'تم حفظ المسار');
                } catch (e) {
                  if (mounted) toast(context, 'تعذر الوصول للمسار', error: true);
                }
              }),
            ]),
            const SizedBox(height: 16),
            const SettingsForm(auditName: 'عدد النسخ المحتفظ بها', fields: [SettingSpec('backup_keep', 'عدد النسخ المحتفظ بها')]),
          ]),
        ),
      SettingsSection(
        title: 'النسخ المتوفرة',
        subtitle: 'ملف النسخة هو وسيلة نقل البيانات الوحيدة عند تغيير الجهاز',
        child: FutureBuilder<List<File>>(
          future: BackupService.list(),
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            if (s.data!.isEmpty) return Text('لا توجد نسخ', style: T.small);
            return Column(children: [
              for (final f in s.data!)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(.04), borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line)),
                  child: Row(children: [
                    const Icon(Icons.storage_rounded, color: C.cyan),
                    const SizedBox(width: 14),
                    Expanded(child: Text(p.basename(f.path), style: T.body)),
                    Text('${(f.lengthSync() / 1024).round()} KB', style: T.small),
                    const SizedBox(width: 14),
                    PHButton('تحقق', kind: BtnKind.soft, onTap: () async {
                      final ok = await BackupService.verify(f.path);
                      if (context.mounted) toast(context, ok ? 'النسخة سليمة' : 'النسخة تالفة', error: !ok);
                    }),
                    if (Perm.isAdmin(role)) ...[
                      const SizedBox(width: 8),
                      PHButton('استعادة', icon: Icons.restore_rounded, kind: BtnKind.danger, onTap: _busy ? null : () => _restore(f)),
                    ],
                  ]),
                ),
            ]);
          },
        ),
      ),
    ]);
    if (widget.embedded) return content;
    return ScreenPad(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const PageHeader('النسخ الاحتياطي والاستعادة'), content])));
  }
}
