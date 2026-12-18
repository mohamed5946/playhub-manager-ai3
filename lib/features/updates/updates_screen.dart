import 'package:flutter/material.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/open_url.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/audit.dart';
import '../../services/update_service.dart';

/// صفحة التحديثات: الإصدار الحالي مقابل آخر إصدار على GitHub،
/// مع زر "تحقق من التحديثات" وقائمة بالإصدارات.
/// التنزيل داخل البرنامج (v1.3.5): المثبّت يُنزَّل ويُتحقق من بصمته
/// SHA-256 قبل عرضه للتثبيت؛ التثبيت نفسه يبقى عبر المثبّت (لا تثبيت صامت).
class UpdatesScreen extends StatefulWidget {
  /// إصدارات أولية للحقن في الاختبارات فقط (تخطّي الجلب من GitHub).
  /// في الاستخدام العادي تبقى null ويُجلب من GitHub.
  final List<GhRelease>? initialReleases;
  const UpdatesScreen({super.key, this.initialReleases});
  @override
  State<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends State<UpdatesScreen> {
  List<GhRelease>? _releases;
  String? _error;
  bool _loading = false;
  bool _downloading = false;
  int _progressReceived = 0;
  int? _progressTotal;
  String? _downloadedPath;
  String? _downloadError;

  @override
  void initState() {
    super.initState();
    if (widget.initialReleases != null) {
      _releases = widget.initialReleases;
    } else {
      _check();
    }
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

  /// تنزيل أحدث إصدار مستقر مع التحقق من بصمته SHA-256.
  Future<void> _download() async {
    final latest = _releases == null ? null : UpdateService.latestStable(_releases!);
    if (latest == null) return;
    setState(() {
      _downloading = true;
      _downloadError = null;
      _downloadedPath = null;
      _progressReceived = 0;
      _progressTotal = null;
    });
    final r = await UpdateService.downloadAndVerify(
      latest,
      onProgress: (received, total) {
        if (mounted) {
          setState(() {
            _progressReceived = received;
            _progressTotal = total;
          });
        }
      },
    );
    if (!mounted) return;
    setState(() {
      _downloading = false;
      if (r.ok) {
        _downloadedPath = r.path;
      } else {
        _downloadError = r.error;
      }
    });
    if (r.ok) {
      await Audit.log('تنزيل تحديث', after: {'version': latest.tag});
    } else {
      Diag.error('updates', 'download: ${r.error}');
    }
  }

  /// تشغيل المثبّت المنزَّل وإغلاق البرنامج.
  Future<void> _install() async {
    if (_downloadedPath == null) return;
    await UpdateService.installAndExit(_downloadedPath!);
  }

  String _mb(int bytes) => (bytes / 1048576).toStringAsFixed(1);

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
          PageHeader('التحديثات', subtitle: 'الإصدارات المستقرة لـ PlayHub Manager على GitHub — التنزيل داخل البرنامج مع التحقق من البصمة قبل التثبيت', actions: [
            PHButton('تحقق من التحديثات', icon: Icons.refresh_rounded, onTap: _loading ? null : _check),
          ]),
          Staggered(
            index: 0,
            child: Glass(
              glow: hasNewer ? C.primary : null,
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: C.primary.withOpacity(.14), borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.system_update_rounded, color: C.primary, size: 28),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text('الإصدار الحالي', style: T.label),
                      const SizedBox(width: 10),
                      Text('v$kAppVersion', style: T.num(22, color: C.primary)),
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
                                  : _downloadedPath != null
                                      ? 'تم تنزيل ${latest.tag} والتحقق من بصمته — جاهز للتثبيت'
                                      : hasNewer
                                          ? 'يوجد إصدار أحدث: ${latest.tag} — نزّله من هنا، وسيتحقق البرنامج من بصمته قبل التثبيت'
                                          : installedNewer
                                              ? 'أنت على إصدار أحدث من آخر إصدار مستقر منشور (${latest.tag})'
                                              : 'أنت على أحدث إصدار (${latest.tag})',
                      style: T.small,
                    ),
                  ]),
                ),
                if (_downloadedPath != null)
                  PHButton('تثبيت الآن', icon: Icons.download_done_rounded, onTap: _install)
                else if (hasNewer)
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    PHButton('تنزيل التحديث', icon: Icons.download_rounded, onTap: _downloading ? null : _download),
                    const SizedBox(height: 8),
                    PHButton('فتح صفحة الإصدار', kind: BtnKind.soft, icon: Icons.open_in_new_rounded, onTap: () => _open(latest.url)),
                  ]),
                ]),
                // شريط تقدم التنزيل في صف لوحده بعرض الكارت تحت الأزرار (v1.3.7) —
                // لا زر فوقه ولا بجانبه.
                if (_downloading) ...[
                  const SizedBox(height: 18),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: _progressTotal == null || _progressTotal == 0 ? null : _progressReceived / _progressTotal!,
                      minHeight: 8,
                      backgroundColor: Colors.white.withOpacity(.08),
                      color: C.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _progressTotal == null || _progressTotal == 0
                        ? 'جارٍ التنزيل... ${_mb(_progressReceived)} MB'
                        : 'جارٍ التنزيل... ${_mb(_progressReceived)} / ${_mb(_progressTotal!)} MB (${(_progressReceived / _progressTotal! * 100).round()}%)',
                    style: T.tiny,
                  ),
                ],
                if (_downloadError != null) ...[
                  const SizedBox(height: 14),
                  Text(_downloadError!, style: T.small.copyWith(color: C.danger)),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 24),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(children: [
                const Icon(Icons.error_outline_rounded, color: C.danger, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: T.small.copyWith(color: C.danger))),
              ]),
            ),
          if (_loading && _releases == null)
            const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
          else if (_releases != null && _releases!.isEmpty)
            EmptyState(
                icon: Icons.inbox_rounded,
                title: 'لا توجد إصدارات على GitHub بعد',
                hint: 'عند نشر أول إصدار مستقر سيظهر هنا مع زر التنزيل',
                actionLabel: 'تحقق من التحديثات',
                onAction: _loading ? null : _check)
          else if (_releases != null && stable.isEmpty)
            EmptyState(
                icon: Icons.science_rounded,
                title: 'لا توجد إصدارات مستقرة منشورة بعد',
                hint: 'الإصدارات التجريبية لا تظهر في هذه القائمة — أول إصدار مستقر سيظهر هنا',
                actionLabel: 'تحقق من التحديثات',
                onAction: _loading ? null : _check)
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
                        Expanded(child: NameText(stable[i].name.isEmpty ? stable[i].tag : stable[i].name, style: T.h3)),
                        if (UpdateService.isNewer(stable[i].tag)) const StatusPill('جديد', C.primary, icon: Icons.fiber_new_rounded),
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
