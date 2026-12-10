import 'package:flutter/material.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/open_url.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../services/update_service.dart';

/// صفحة التحديثات: الإصدار الحالي مقابل آخر إصدار على GitHub،
/// مع زر "تحقق من التحديثات" وقائمة بالإصدارات. قراءة فقط — لا تثبيت تلقائي.
class UpdatesScreen extends StatefulWidget {
  const UpdatesScreen({super.key});
  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  List<GhRelease>? _releases;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await UpdateService.fetchReleases();
      if (!mounted) return;
      setState(() => _releases = list);
    } catch (e) {
      Diag.error('updates', e.toString());
      if (!mounted) return;
      setState(() => _error = 'تعذر الوصول إلى GitHub — تحقق من الإنترنت ثم أعد المحاولة');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(String url) async {
    if (url.isEmpty) return;
    try {
      await openUrl(url);
    } catch (e) {
      Diag.error('updates', 'open url: $e');
      if (mounted) toast(context, 'تعذر فتح الرابط', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    // v1.3.4: القائمة الرئيسية مستقرة فقط؛ «الأحدث» هو أحدث إصدار مستقر،
    // ولا يُقال أبدًا إن إصدارًا أقدم هو الأحدث بينما المثبّت أحدث منه.
    final stable = _releases == null ? const <GhRelease>[] : UpdateService.stableReleases(_releases!);
    final latest = _releases == null ? null : UpdateService.latestStable(_releases!);
    final hasNewer = latest != null && UpdateService.isNewer(latest.tag);
    final installedNewer = latest != null && UpdateService.compareVersions(kAppVersion, latest.tag) > 0;
    return ScreenPad(
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PageHeader('التحديثات', subtitle: 'الإصدارات المستقرة لـ PlayHub Manager على GitHub — التثبيت يدوي من صفحة الإصدار', actions: [
            PHButton('تحقق من التحديثات', icon: Icons.refresh_rounded, onTap: _loading ? null : _check),
          ]),
          Staggered(
            index: 0,
            child: Glass(
              glow: hasNewer ? C.cyan : null,
              padding: const EdgeInsets.all(24),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: C.cyan.withOpacity(.14), borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.system_update_rounded, color: C.cyan, size: 28),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('الإصدار الحالي', style: T.label),
                      const SizedBox(width: 10),
                      Text('v$kAppVersion', style: T.num(22, color: C.cyan)),
                    ]),
                    const SizedBox(height: 4),
                    Text(
                      _loading
                          ? 'جارٍ التحقق...'
                          : _releases == null
                              ? 'لم تُجلب الإصدارات بعد'
                              : latest == null
                                  ? (_releases!.isEmpty
                                      ? 'لا توجد إصدارات على GitHub بعد'
                                      : 'لا توجد إصدارات مستقرة منشورة بعد — الإصدارات الحالية تجريبية فقط')
                                  : hasNewer
                                      ? 'يوجد إصدار أحدث: ${latest.tag} — افتح صفحته للتنزيل'
                                      : installedNewer
                                          ? 'أنت على إصدار أحدث من آخر إصدار مستقر منشور (${latest.tag})'
                                          : 'أنت على أحدث إصدار (${latest.tag})',
                      style: T.small,
                    ),
                  ]),
                ),
                if (hasNewer)
                  PHButton('فتح صفحة الإصدار', icon: Icons.open_in_new_rounded, onTap: () => _open(latest.url)),
              ]),
            ),
          ),
          const SizedBox(height: 24),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, color: C.red, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: T.small.copyWith(color: C.red))),
              ]),
            ),
          if (_loading && _releases == null)
            const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
          else if (_releases != null && _releases!.isEmpty)
            const EmptyState(icon: Icons.inbox_rounded, title: 'لا توجد إصدارات على GitHub بعد')
          else if (_releases != null && stable.isEmpty)
            const EmptyState(
                icon: Icons.science_rounded,
                title: 'لا توجد إصدارات مستقرة منشورة بعد',
                hint: 'الإصدارات التجريبية لا تظهر في هذه القائمة')
          else if (_releases != null)
            for (int i = 0; i < stable.length; i++)
              Staggered(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Glass(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Text(stable[i].name.isEmpty ? stable[i].tag : stable[i].name, style: T.h3)),
                        if (UpdateService.isNewer(stable[i].tag)) const StatusPill('جديد', C.cyan, icon: Icons.fiber_new_rounded),
                        const SizedBox(width: 8),
                        Text(
                          stable[i].publishedAt == null ? '' : fmtDate(stable[i].publishedAt!.millisecondsSinceEpoch),
                          style: T.tiny,
                        ),
                      ]),
                      if (stable[i].body.trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          stable[i].body.trim(),
                          style: T.small,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 12),
                      PHButton('فتح صفحة الإصدار', kind: BtnKind.soft, icon: Icons.open_in_new_rounded, onTap: () => _open(stable[i].url)),
                    ]),
                  ),
                ),
              ),
        ]),
      ),
    );
  }
}
