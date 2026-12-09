import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/report_repo.dart';
import '../../repos/session_repo.dart';
import '../shell/alerts.dart';
import '../shell/app_shell.dart';
import '../stations/live.dart';
import '../stations/session_dialogs.dart';

final _todayProvider = FutureProvider<Summary>((ref) {
  ref.watch(revisionProvider);
  final n = DateTime.now();
  return ReportRepo.summary(startOfDay(n), endOfDay(n));
});

final _weekProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  final n = DateTime.now();
  return ReportRepo.revenueByDay(startOfDay(n.subtract(const Duration(days: 6))), endOfDay(n));
});

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider)!;
    final today = ref.watch(_todayProvider).valueOrNull;
    final parts = ref.watch(partitionsProvider).valueOrNull ?? const [];
    final sessions = ref.watch(openSessionsProvider).valueOrNull ?? const [];
    final week = ref.watch(_weekProvider).valueOrNull ?? const [];
    final alerts = ref.watch(alertsProvider);
    final byPart = {for (final s in sessions) toI(s['partition_id']): s};
    final running = sessions.where((s) => s['status'] != 'ended').length;
    final usable = parts.where((p) => p['status'] == 'available').length;
    final free = usable - sessions.length;
    final h = DateTime.now().hour;
    final greet = h < 12 ? 'صباح الخير' : (h < 18 ? 'مساء الخير' : 'مساء النور');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(36, 30, 36, 30),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Staggered(index: 0, child: Text('$greet، ${user.username}', style: T.display)),
        const SizedBox(height: 4),
        Staggered(index: 1, child: Text('هذه نظرة سريعة على المحل الآن', style: T.bodyDim)),
        const SizedBox(height: 26),
        LayoutBuilder(builder: (context, c) {
          final w = (c.maxWidth - 3 * 18) / 4;
          Widget tile(int i, Widget t) => Staggered(index: i + 2, child: SizedBox(width: w < 230 ? c.maxWidth / 2 - 9 : w, child: t));
          return Wrap(spacing: 18, runSpacing: 18, children: [
            tile(0, StatTile(label: 'إيراد اليوم', icon: Icons.payments_rounded, color: C.cyan, value: CountUp(value: today?.revenue ?? 0, style: T.num(32, color: C.text), format: egp), foot: '${today?.invoices ?? 0} فاتورة')),
            tile(1, StatTile(label: 'جلسات جارية', icon: Icons.play_circle_rounded, color: C.green, value: CountUp(value: running.toDouble(), style: T.num(32)), foot: 'من ${parts.length} غرفة')),
            tile(2, StatTile(label: 'غرف متاحة', icon: Icons.meeting_room_rounded, color: C.electric, value: CountUp(value: (free < 0 ? 0 : free).toDouble(), style: T.num(32)), foot: 'جاهزة لجلسة جديدة')),
            tile(3, StatTile(label: 'صافي اليوم', icon: Icons.trending_up_rounded, color: C.violet, value: CountUp(value: today?.net ?? 0, style: T.num(32), format: egp), foot: 'بعد المصروفات ${egp(today?.expenses ?? 0)}')),
          ]);
        }),
        const SizedBox(height: 24),
        LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth > 1000;
          final left = _Live(parts: parts, byPart: byPart);
          final right = Column(children: [
            _WeekChart(week: week),
            const SizedBox(height: 18),
            _AlertsCard(alerts: alerts),
          ]);
          return wide
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 6, child: left), const SizedBox(width: 18), Expanded(flex: 5, child: right)])
              : Column(children: [left, const SizedBox(height: 18), right]);
        }),
        const SizedBox(height: 24),
        Staggered(
          index: 8,
          child: Wrap(spacing: 12, runSpacing: 12, children: [
            PHButton('الأجهزة', icon: Icons.sports_esports_rounded, onTap: () => navigate(context, ref, 'stations')),
            PHButton('كاشير سريع', icon: Icons.bolt_rounded, kind: BtnKind.soft, onTap: () => navigate(context, ref, 'quick')),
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
      index: 6,
      child: Glass(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('حالة الغرف الآن', style: T.h3),
          const SizedBox(height: 14),
          if (parts.isEmpty)
            const EmptyState(icon: Icons.sports_esports_rounded, title: 'لا توجد أجهزة')
          else
            for (final p in parts)
              Builder(builder: (_) {
                final s = byPart[p['id'] as int];
                final st = PartitionState.of(p, s);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: C.line),
                  ),
                  child: Row(children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: st.color, shape: BoxShape.circle, boxShadow: [BoxShadow(color: st.color.withOpacity(.8), blurRadius: 8)])),
                    const SizedBox(width: 14),
                    Expanded(child: Text('${p['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700))),
                    if (s != null) ...[
                      LiveTimer(session: s, size: 18),
                      const SizedBox(width: 18),
                      LiveAmount(session: s, size: 16),
                    ] else
                      Text(st.label, style: T.small.copyWith(color: st.color)),
                  ]),
                );
              }),
        ]),
      ),
    );
  }
}

class _WeekChart extends StatelessWidget {
  final List<Map<String, Object?>> week;
  const _WeekChart({required this.week});
  @override
  Widget build(BuildContext context) {
    final days = [for (var i = 6; i >= 0; i--) DateTime.now().subtract(Duration(days: i))];
    String key(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
    final map = {for (final r in week) r['day'] as String: toD(r['revenue'])};
    final vals = [for (final d in days) map[key(d)] ?? 0.0];
    final maxV = vals.fold<double>(0, (a, b) => b > a ? b : a);
    const names = ['إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
    return Staggered(
      index: 7,
      child: Glass(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('إيراد آخر 7 أيام', style: T.h3),
          const SizedBox(height: 18),
          SizedBox(
            height: 150,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              for (int i = 0; i < 7; i++)
                Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text(vals[i] == 0 ? '' : num0(vals[i]), style: T.tiny),
                  const SizedBox(height: 4),
                  GrowBar(fraction: maxV == 0 ? 0 : vals[i] / maxV, height: 96, width: 22, color: i == 6 ? C.cyan : C.electric),
                  const SizedBox(height: 6),
                  Text(names[days[i].weekday - 1], style: T.tiny),
                ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _AlertsCard extends StatelessWidget {
  final List<AlertItem> alerts;
  const _AlertsCard({required this.alerts});
  @override
  Widget build(BuildContext context) {
    return Staggered(
      index: 8,
      child: Glass(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('تنبيهات', style: T.h3),
          const SizedBox(height: 12),
          if (alerts.isEmpty)
            Row(children: [const Icon(Icons.check_circle_rounded, color: C.green), const SizedBox(width: 10), Text('كل شيء على ما يرام', style: T.bodyDim)])
          else
            for (final a in alerts.take(5))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Icon(a.icon, color: a.color, size: 20),
                  const SizedBox(width: 12),
                  Expanded(child: Text('${a.title} — ${a.detail}', style: T.small.copyWith(color: C.text), maxLines: 2, overflow: TextOverflow.ellipsis)),
                ]),
              ),
        ]),
      ),
    );
  }
}
