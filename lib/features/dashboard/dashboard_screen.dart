import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/report_repo.dart';
import '../../repos/session_repo.dart' show SType;
import '../shell/alerts.dart';
import '../shell/app_shell.dart';
import '../stations/live.dart';
import '../stations/session_dialogs.dart';

final _todayProvider = FutureProvider<Summary>((ref) {
  ref.watch(revisionProvider);
  final n = DateTime.now();
  return ReportRepo.summary(startOfDay(n), endOfDay(n));
});

final _yesterdayProvider = FutureProvider<Summary>((ref) {
  ref.watch(revisionProvider);
  final n = DateTime.now().subtract(const Duration(days: 1));
  return ReportRepo.summary(startOfDay(n), endOfDay(n));
});

final _weekProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  final n = DateTime.now();
  return ReportRepo.revenueByDay(startOfDay(n.subtract(const Duration(days: 6))), endOfDay(n));
});

// ===== v1.3.7: أرقام كبيرة مختصرة في بطاقات لوحة التحكم =====
/// اختصار بخانة عشرية واحدة عند الحاجة: 25,400 ← «25.4 ألف»،
/// 1,500,000 ← «1.5 مليون» (لا تُقرَّب لنصف مليون)، و2,000,000 ← «2 مليون»
/// بلا كسر صفري. الرقم الكامل يظهر في Tooltip البطاقة. أقل من ألف كما هو.
String compactNumberAr(num v) {
  final a = v.abs();
  if (a < 1000) return num0(v);
  const units = [(1000000000, 'مليار'), (1000000, 'مليون'), (1000, 'ألف')];
  for (var i = 0; i < units.length; i++) {
    final (div, label) = units[i];
    if (a < div) continue;
    // تقريب لخانة عشرية واحدة؛ إن وصل 1000 (999,950 ← 1000 ألف)
    // يُرقَّى للوحدة الأعلى بدل عرض «1000 ألف».
    var scaled = (v / div * 10).round() / 10;
    var unit = label;
    if (scaled.abs() >= 1000 && i > 0) {
      scaled = (v / units[i - 1].$1 * 10).round() / 10;
      unit = units[i - 1].$2;
    }
    final text = scaled == scaled.roundToDouble()
        ? '${scaled.round()}'
        : scaled.toStringAsFixed(1);
    return '$text $unit';
  }
  return num0(v);
}

/// مثل [compactNumberAr] بالجنيه: أقل من ألف بالصيغة الكاملة المعتادة.
String compactEgpAr(num v) => v.abs() < 1000 ? egp(v) : '${compactNumberAr(v)} ج.م';

/// شارة تغيّر الإيراد عن امبارح بلون حسب المعنى: الزيادة خضراء،
/// والنقصان أحمر، والثبات باهت. امبارح صفر أو أقل ← لا شارة أصلًا
/// (بدل نسبة لا نهائية أو NaN%).
({String label, Color color, IconData icon})? revenueChangeBadge(double today, double yesterday) {
  if (yesterday <= 0 || !today.isFinite || !yesterday.isFinite) return null;
  final pct = ((today - yesterday) / yesterday * 100).round();
  if (pct > 0) return (label: '+$pct% عن امبارح', color: C.green, icon: Icons.trending_up_rounded);
  if (pct < 0) return (label: '$pct% عن امبارح', color: C.red, icon: Icons.trending_down_rounded);
  return (label: 'زي امبارح', color: C.text2, icon: Icons.remove_rounded);
}

/// هل يلزم تنبيه الدراعات؟ (v1.3.7) بلا دراع سليم معيّن لوحدة لا تبدأ
/// أي جلسة. null = لسه بيحمّل، فلا تنبيه كاذب أثناء التحميل.
bool needsControllerSetup(List<Map<String, Object?>>? controllers) {
  if (controllers == null) return false;
  return !controllers.any((c) => c['partition_id'] != null && c['status'] == 'ok');
}

/// فتح الإعدادات على تبويب الأجهزة والدراعات مباشرة.
void _openControllerSettings(BuildContext context, WidgetRef ref) {
  ref.read(settingsTabProvider.notifier).state = 'partitions';
  navigate(context, ref, 'settings');
}

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider)!;
    final today = ref.watch(_todayProvider).valueOrNull;
    final yesterday = ref.watch(_yesterdayProvider).valueOrNull;
    final parts = ref.watch(partitionsProvider).valueOrNull ?? const [];
    final sessions = ref.watch(openSessionsProvider).valueOrNull ?? const [];
    final week = ref.watch(_weekProvider).valueOrNull ?? const [];
    final alerts = ref.watch(alertsProvider);
    final controllers = ref.watch(controllersProvider).valueOrNull;
    final needsCtrls = needsControllerSetup(controllers);
    final byPart = {for (final s in sessions) toI(s['partition_id']): s};
    final running = sessions.where((s) => s['status'] != 'ended').length;
    final usable = parts.where((p) => p['status'] == 'available').length;
    final free = usable - sessions.length;
    final h = DateTime.now().hour;
    final greet = h < 12 ? 'صباح الخير' : (h < 18 ? 'مساء الخير' : 'مساء النور');
    final badge = (today == null || yesterday == null) ? null : revenueChangeBadge(today.revenue, yesterday.revenue);
    // حالة فاضية: يوم بلا أي حركة — إرشاد وزر بدل أصفار صامتة.
    final quietDay = today != null && today.invoices == 0 && running == 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(SP.page, SP.xl, SP.page, SP.xl),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Staggered(index: 0, child: Text('$greet، ${user.username}', style: T.display)),
        const SizedBox(height: SP.xs),
        Staggered(index: 1, child: Text('هذه نظرة سريعة على المحل الآن', style: T.bodyDim)),
        const SizedBox(height: SP.xl),
        if (quietDay) ...[
          Staggered(
            index: 2,
            child: Glass(
              padding: const EdgeInsets.all(SP.card),
              child: Row(children: [
                const Icon(Icons.sports_esports_rounded, color: C.cyan, size: 28),
                const SizedBox(width: SP.lg),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('لسه مفيش حركة النهاردة', style: T.h3),
                    const SizedBox(height: SP.xs),
                    Text('ابدأ أول جلسة من شاشة الأجهزة، والإيراد والجلسات هيظهروا هنا على طول.', style: T.small),
                  ]),
                ),
                const SizedBox(width: SP.lg),
                PHButton('ابدأ جلسة', icon: Icons.play_arrow_rounded, kind: BtnKind.success, onTap: () => navigate(context, ref, 'stations')),
              ]),
            ),
          ),
          const SizedBox(height: SP.gap),
        ],
        LayoutBuilder(builder: (context, c) {
          // كروت متساوية العرض والارتفاع بفجوة موحدة (SP.gap) في كل مقاس:
          // 4 في صف، أو 2×2، أو عمود — لا مستطيلات متفاوتة.
          final tiles = <Widget>[
            Staggered(index: 3, child: 
              Tooltip(
                message: 'إيراد اليوم بالكامل: ${egp(today?.revenue ?? 0)}',
                child: StatTile(
                  label: 'إيراد اليوم',
                  icon: Icons.payments_rounded,
                  color: C.cyan,
                  value: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    CountUp(value: today?.revenue ?? 0, style: T.num(32, color: C.text), format: compactEgpAr),
                    if (badge != null) ...[
                      const SizedBox(height: SP.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: SP.md, vertical: SP.xs),
                        decoration: BoxDecoration(
                          color: badge.color.withOpacity(.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: badge.color.withOpacity(.4)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(badge.icon, size: 14, color: badge.color),
                          const SizedBox(width: SP.xs),
                          Text(badge.label, style: T.tiny.copyWith(color: badge.color, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    ],
                  ]),
                  foot: '${today?.invoices ?? 0} فاتورة',
                ),
              ),
            ),
            Staggered(index: 4, child: 
              Tooltip(
                message: 'جلسات جارية الآن: $running',
                child: StatTile(label: 'جلسات جارية', icon: Icons.play_circle_rounded, color: C.green, value: CountUp(value: running.toDouble(), style: T.num(32), format: compactNumberAr), foot: 'من ${parts.length} غرفة'),
              ),
            ),
            Staggered(index: 5, child: 
              Tooltip(
                message: 'غرف متاحة الآن: ${free < 0 ? 0 : free}',
                child: StatTile(label: 'غرف متاحة', icon: Icons.meeting_room_rounded, color: C.electric, value: CountUp(value: (free < 0 ? 0 : free).toDouble(), style: T.num(32), format: compactNumberAr), foot: 'جاهزة لجلسة جديدة'),
              ),
            ),
            Staggered(index: 6, child: 
              Tooltip(
                message: 'صافي اليوم بالكامل: ${egp(today?.net ?? 0)} — المصروفات: ${egp(today?.expenses ?? 0)}',
                child: StatTile(label: 'صافي اليوم', icon: Icons.trending_up_rounded, color: C.violet, value: CountUp(value: today?.net ?? 0, style: T.num(32), format: compactEgpAr), foot: 'بعد المصروفات ${compactEgpAr(today?.expenses ?? 0)}'),
              ),
            ),
          ];
          Widget rowOf(List<Widget> ts) => IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (int i = 0; i < ts.length; i++) ...[
                    if (i > 0) const SizedBox(width: SP.gap),
                    Expanded(child: ts[i]),
                  ],
                ]),
              );
          if (c.maxWidth >= 920) return rowOf(tiles);
          if (c.maxWidth >= 560) {
            return Column(children: [rowOf(tiles.sublist(0, 2)), const SizedBox(height: SP.gap), rowOf(tiles.sublist(2))]);
          }
          return Column(children: [
            for (int i = 0; i < tiles.length; i++) ...[
              if (i > 0) const SizedBox(height: SP.gap),
              tiles[i],
            ],
          ]);
        }),
        const SizedBox(height: SP.xl),
        LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth > 1000;
          final left = _Live(parts: parts, byPart: byPart);
          final right = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _WeekChart(week: week),
            const SizedBox(height: SP.gap),
            _AlertsCard(alerts: alerts, needsControllers: needsCtrls),
          ]);
          return wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 6, child: left), const SizedBox(width: SP.lg), Expanded(flex: 5, child: right)])
              : Column(children: [left, const SizedBox(height: SP.gap), right]);
        }),
        const SizedBox(height: SP.xl),
        Staggered(
          index: 9,
          child: Wrap(spacing: SP.md, runSpacing: SP.md, children: [
            PHButton('الأجهزة', icon: Icons.sports_esports_rounded, onTap: () => navigate(context, ref, 'stations')),
            PHButton('الورديات', icon: Icons.schedule_rounded, kind: BtnKind.soft, onTap: () => navigate(context, ref, 'shifts')),
            PHButton('العملاء', icon: Icons.groups_rounded, kind: BtnKind.soft, onTap: () => navigate(context, ref, 'customers')),
          ]),
        ),
      ]),
    );
  }
}

class _Live extends ConsumerWidget {
  final List<Map<String, Object?>> parts;
  final Map<int, Map<String, Object?>> byPart;
  const _Live({required this.parts, required this.byPart});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Staggered(
      index: 7,
      child: Glass(
        padding: const EdgeInsets.all(SP.card),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('حالة الغرف الآن', style: T.h3),
          const SizedBox(height: SP.md),
          if (parts.isEmpty) ...[
            const EmptyState(
              icon: Icons.sports_esports_rounded,
              title: 'لا توجد أجهزة لسه',
              hint: 'ضيف الغرف والدراعات من الإعدادات عشان تقدر تبدأ جلسات.',
            ),
            Center(
              child: PHButton('ضيف الأجهزة والدراعات', icon: Icons.add_rounded, onTap: () => _openControllerSettings(context, ref)),
            ),
          ] else
            for (final p in parts)
              Builder(builder: (_) {
                final s = byPart[p['id'] as int];
                final st = PartitionState.of(p, s);
                return Container(
                  margin: const EdgeInsets.only(bottom: SP.md),
                  padding: const EdgeInsets.symmetric(horizontal: SP.lg, vertical: SP.md),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.04),
                    borderRadius: BorderRadius.circular(R.m),
                    border: Border.all(color: C.line),
                  ),
                  child: Column(children: [
                    Row(children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: st.color, shape: BoxShape.circle, boxShadow: [BoxShadow(color: st.color.withOpacity(.8), blurRadius: 8)])),
                      const SizedBox(width: SP.md),
                      Expanded(child: Text('${p['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700))),
                      if (s != null) ...[
                        LiveTimer(session: s, size: 18),
                        const SizedBox(width: SP.lg),
                        LiveAmount(session: s, size: 16),
                      ] else
                        Text(st.label, style: T.small.copyWith(color: st.color)),
                    ]),
                    // v1.3.7: شريط تقدم الجلسة محددة المدة ظاهر هنا كمان،
                    // مش في بطاقة الجهاز بس.
                    if (s != null && s['type'] == SType.fixed) ...[
                      const SizedBox(height: SP.md),
                      SessionProgress(session: s),
                    ],
                  ]),
                );
              }),
        ]),
      ),
    );
  }
}

class _WeekChart extends ConsumerWidget {
  final List<Map<String, Object?>> week;
  const _WeekChart({required this.week});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = [for (var i = 6; i >= 0; i--) DateTime.now().subtract(Duration(days: i))];
    String key(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
    final map = {for (final r in week) r['day'] as String: toD(r['revenue'])};
    final vals = [for (final d in days) map[key(d)] ?? 0.0];
    final maxV = vals.fold<double>(0, (a, b) => b > a ? b : a);
    const names = ['إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
    return Staggered(
      index: 8,
      child: Glass(
        padding: const EdgeInsets.all(SP.card),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('إيراد آخر 7 أيام', style: T.h3),
          const SizedBox(height: SP.gap),
          if (maxV <= 0) ...[
            // حالة فاضية بإرشاد وزر بدل أعمدة صفرية بلا معنى.
            Text('لسه مفيش إيراد في آخر 7 أيام — أول جلسة مدفوعة هتظهر هنا.', style: T.small),
            const SizedBox(height: SP.md),
            PHButton('ابدأ جلسة', icon: Icons.play_arrow_rounded, kind: BtnKind.soft, onTap: () => navigate(context, ref, 'stations')),
          ] else
            SizedBox(
              height: 150,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                for (int i = 0; i < 7; i++)
                  Expanded(child: Tooltip(
                    message: '${names[days[i].weekday - 1]}: ${egp(vals[i])}',
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text(vals[i] == 0 ? '' : compactNumberAr(vals[i]), style: T.tiny),
                      const SizedBox(height: SP.xs),
                      GrowBar(fraction: maxV == 0 ? 0 : vals[i] / maxV, height: 96, width: 22, color: i == 6 ? C.cyan : C.electric),
                      const SizedBox(height: SP.sm),
                      Text(names[days[i].weekday - 1], style: T.tiny),
                    ]),
                  )),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _AlertsCard extends ConsumerWidget {
  final List<AlertItem> alerts;
  final bool needsControllers;
  const _AlertsCard({required this.alerts, this.needsControllers = false});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Staggered(
      index: 8,
      child: Glass(
        padding: const EdgeInsets.all(SP.card),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('تنبيهات', style: T.h3),
          const SizedBox(height: SP.md),
          // v1.3.7: صفر دراعات معيّنة = مفيش جلسات أصلًا، فده تنبيه
          // صريح بزر يوصل للإعداد، مش «كل شيء على ما يرام».
          if (needsControllers) ...[
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.warning_amber_rounded, color: C.amber, size: 20),
              const SizedBox(width: SP.md),
              Expanded(
                child: Text(
                  'سجّل الدراعات عشان تقدر تبدأ جلسات — مفيش دراع سليم معيّن لأي غرفة لسه.',
                  style: T.small.copyWith(color: C.text),
                ),
              ),
            ]),
            const SizedBox(height: SP.md),
            PHButton('سجّل الدراعات', icon: Icons.sports_esports_rounded, kind: BtnKind.soft, onTap: () => _openControllerSettings(context, ref)),
            if (alerts.isNotEmpty) const SizedBox(height: SP.sm),
          ],
          if (alerts.isEmpty && !needsControllers)
            Row(children: [const Icon(Icons.check_circle_rounded, color: C.green), const SizedBox(width: SP.sm), Text('كل شيء على ما يرام', style: T.bodyDim)])
          else
            for (final a in alerts.take(5))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: SP.sm),
                child: Row(children: [
                  Icon(a.icon, color: a.color, size: 20),
                  const SizedBox(width: SP.md),
                  Expanded(child: Text('${a.title} — ${a.detail}', style: T.small.copyWith(color: C.text), maxLines: 2, overflow: TextOverflow.ellipsis)),
                ]),
              ),
        ]),
      ),
    );
  }
}
