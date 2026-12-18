import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/report_repo.dart';
import '../../services/breakeven.dart';

/// تحليلات الأعمال: الإشغال والإيراد ونقطة التعادل (القسم 11.4)
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});
  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  int _days = 30;
  String _view = 'occupancy';

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('تحليلات الأعمال', subtitle: 'قرارات أوضح من بيانات المحل الفعلية', actions: [
          Seg<String>(items: const [('occupancy', 'الإشغال'), ('revenue', 'الإيراد'), ('breakeven', 'نقطة التعادل')], value: _view, onChanged: (v) => setState(() => _view = v)),
          if (_view != 'breakeven') Seg<int>(items: const [(7, '7 أيام'), (30, '30 يوم'), (90, '90 يوم')], value: _days, onChanged: (v) => setState(() => _days = v)),
        ]),
        Expanded(
          child: SingleChildScrollView(
            child: switch (_view) {
              'revenue' => _Revenue(days: _days),
              'breakeven' => const _BreakEvenView(),
              _ => _Occupancy(days: _days),
            },
          ),
        ),
      ]),
    );
  }
}

class _Occupancy extends StatelessWidget {
  final int days;
  const _Occupancy({required this.days});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final from = startOfDay(now.subtract(Duration(days: days - 1)));
    final to = endOfDay(now);
    return FutureBuilder<List<Object>>(
      future: Future.wait([ReportRepo.occupancy(from, to), ReportRepo.revenueByPartition(from, to)]),
      builder: (c, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final occ = s.data![0] as Occupancy;
        final parts = s.data![1] as List<Map<String, Object?>>;
        final maxH = occ.byHour.fold<double>(0, (a, b) => b > a ? b : a);
        final maxD = occ.byWeekday.fold<double>(0, (a, b) => b > a ? b : a);
        final openMin = ReportRepo.openMinutesPerDay() * days;
        const dn = ['إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];
        var peakH = 0, quietH = 0;
        for (var i = 0; i < 24; i++) {
          if (occ.byHour[i] > occ.byHour[peakH]) peakH = i;
        }
        // أهدأ ساعة ضمن ساعات النشاط
        var minV = double.infinity;
        for (var i = 0; i < 24; i++) {
          if (occ.byHour[i] > 0 && occ.byHour[i] < minV) {
            minV = occ.byHour[i];
            quietH = i;
          }
        }
        var busyD = 0;
        for (var i = 0; i < 7; i++) {
          if (occ.byWeekday[i] > occ.byWeekday[busyD]) busyD = i;
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 18, runSpacing: 18, children: [
            Staggered(index: 0, child: SizedBox(width: 260, child: StatTile(label: 'ساعة الذروة', icon: Icons.local_fire_department_rounded, color: C.primary, value: Text(maxH == 0 ? '-' : fmtHour12(peakH), style: T.num(30)))),),
            Staggered(index: 1, child: SizedBox(width: 260, child: StatTile(label: 'ساعة الركود', icon: Icons.nightlight_round, color: C.neutral, value: Text(minV == double.infinity ? '-' : fmtHour12(quietH), style: T.num(30))))),
            Staggered(index: 2, child: SizedBox(width: 260, child: StatTile(label: 'أكثر الأيام ازدحامًا', icon: Icons.calendar_month_rounded, color: C.primary, value: Text(maxD == 0 ? '-' : dn[busyD], style: T.num(30))))),
          ]),
          const SizedBox(height: 22),
          Staggered(
            index: 3,
            child: Glass(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('الإشغال على مدار اليوم (دقائق لعب)', style: T.h3),
                const SizedBox(height: 20),
                SizedBox(
                  height: 190,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    for (int h = 0; h < 24; h++)
                      Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        GrowBar(fraction: maxH == 0 ? 0 : occ.byHour[h] / maxH, height: 150, width: 16, color: h == peakH && maxH > 0 ? C.primary : C.primaryDeep),
                        const SizedBox(height: 6),
                        Text(fmtHour12Short(h), style: T.tiny),
                      ]),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          Staggered(
            index: 4,
            child: Glass(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('أيام الأسبوع', style: T.h3),
                const SizedBox(height: 20),
                SizedBox(
                  height: 170,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                    for (int i = 0; i < 7; i++)
                      Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        GrowBar(fraction: maxD == 0 ? 0 : occ.byWeekday[i] / maxD, height: 130, width: 30, color: i == busyD && maxD > 0 ? C.primary : C.primaryDeep),
                        const SizedBox(height: 6),
                        Text(dn[i], style: T.tiny),
                      ]),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          Text('مقارنة أداء الأجهزة', style: T.h3),
          const SizedBox(height: 12),
          PHTable(
            flex: const [1.6, 1, 1.2, 1.5, 1.8],
            headers: const ['الغرفة', 'الجلسات', 'ساعات اللعب', 'معدل الإشغال', 'الإيراد'],
            rows: [
              for (final p in parts)
                [
                  NameText('${p['name']}', style: T.body.copyWith(fontWeight: FontWeight.w700)),
                  Text('${p['sessions']}', style: T.num(14, w: FontWeight.w600)),
                  Text(fmtMinutes(toI(p['minutes'])), style: T.num(14, w: FontWeight.w600)),
                  _rate(openMin == 0 ? 0 : (occ.byPartition[toI(p['id'])] ?? 0) / openMin),
                  // الإيراد بمحاذاة اليسار (بعيدًا عن عمود الإشغال) — v1.3.4.
                  Text(egp(toD(p['revenue'])), style: T.num(14, color: C.primary), textAlign: TextAlign.left),
                ],
            ],
          ),
        ]);
      },
    );
  }

  Widget _rate(double f) {
    final v = f.clamp(0.0, 1.0);
    // v1.3.4: النسبة على يمين الخلية بعرض ثابت (بعيدًا عن عمود الإيراد)،
    // والشريط يمتد يسارًا، وفاصل رأسي قبل الإيراد — فلا تلتصق «0%» برقم
    // الإيراد أبدًا (كانت تظهر «5000% ج.م»).
    return Row(children: [
      SizedBox(
        width: 38,
        child: Text('${(v * 100).round()}%', style: T.num(12, w: FontWeight.w700), textAlign: TextAlign.right),
      ),
      const SizedBox(width: 10),
      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(6), child: LinearProgressIndicator(value: v, minHeight: 8, backgroundColor: Colors.white.withOpacity(.08), valueColor: AlwaysStoppedAnimation(v > .6 ? C.success : (v > .3 ? C.primary : C.warning))))),
      const SizedBox(width: 12),
      Container(width: 1, height: 22, color: C.line),
    ]);
  }
}

class _Revenue extends StatelessWidget {
  final int days;
  const _Revenue({required this.days});
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final from = startOfDay(now.subtract(Duration(days: days - 1)));
    final to = endOfDay(now);
    final pf = from - days * 86400000;
    final pt = from - 1;
    return FutureBuilder<List<Object>>(
      future: Future.wait([ReportRepo.summary(from, to), ReportRepo.summary(pf, pt), ReportRepo.revenueByPartition(from, to), ReportRepo.byServiceType(from, to), ReportRepo.revenueByDay(from, to)]),
      builder: (c, s) {
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final cur = s.data![0] as Summary;
        final prev = s.data![1] as Summary;
        final parts = s.data![2] as List<Map<String, Object?>>;
        final svc = s.data![3] as List<Map<String, Object?>>;
        final daily = s.data![4] as List<Map<String, Object?>>;
        final hoursOpen = ReportRepo.openMinutesPerDay() / 60 * days;
        final change = prev.revenue == 0 ? null : (cur.revenue - prev.revenue) / prev.revenue * 100;
        const names = {'payg': kLabelPayg, 'fixed': 'مدة محددة', 'open': 'مفتوحة', 'package': 'باقات', 'vip': kLabelVip, 'multi': kLabelMulti};
        final maxD = daily.fold<double>(0, (a, r) => toD(r['revenue']) > a ? toD(r['revenue']) : a);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 18, runSpacing: 18, children: [
            Staggered(index: 0, child: SizedBox(width: 260, child: StatTile(label: 'إيراد الفترة', icon: Icons.payments_rounded, color: C.primary, value: CountUp(value: cur.revenue, style: T.num(28), format: egp), foot: change == null ? 'لا توجد فترة سابقة للمقارنة' : null, footWidget: change == null ? null : DeltaPill(change, meaning: DeltaMeaning.higherIsGood, suffix: 'عن الفترة السابقة')))),
            Staggered(index: 1, child: SizedBox(width: 260, child: StatTile(label: 'متوسط الفاتورة', icon: Icons.receipt_long_rounded, color: C.primary, value: CountUp(value: cur.avgInvoice, style: T.num(28), format: egp), foot: '${cur.invoices} فاتورة'))),
            Staggered(index: 2, child: SizedBox(width: 260, child: StatTile(label: 'إيراد لكل ساعة تشغيل', icon: Icons.schedule_rounded, color: C.primary, value: CountUp(value: hoursOpen == 0 ? 0 : cur.revenue / hoursOpen, style: T.num(28), format: egp), foot: 'حسب ساعات التشغيل المضبوطة'))),
          ]),
          const SizedBox(height: 22),
          Staggered(
            index: 3,
            child: Glass(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('الإيراد اليومي', style: T.h3),
                const SizedBox(height: 18),
                SizedBox(
                  height: 190,
                  child: daily.isEmpty
                      ? Center(child: Text('لا توجد بيانات', style: T.small))
                      : SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            for (final r in daily)
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                                  GrowBar(fraction: maxD == 0 ? 0 : toD(r['revenue']) / maxD, height: 140, width: 22),
                                  const SizedBox(height: 6),
                                  Text(fmtIsoDay('${r['day']}', withYear: false), style: T.tiny),
                                ]),
                              ),
                          ]),
                        ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 22),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الإيراد لكل جهاز', style: T.h3),
              const SizedBox(height: 12),
              PHTable(headers: const ['الغرفة', 'الإيراد'], rows: [for (final p in parts) [NameText('${p['name']}', style: T.body), Text(egp(toD(p['revenue'])), style: T.num(14, color: C.primary))]]),
            ])),
            const SizedBox(width: 18),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('الإيراد حسب نوع الخدمة', style: T.h3),
              const SizedBox(height: 12),
              PHTable(headers: const ['النوع', 'الجلسات', 'الإيراد'], rows: [for (final r in svc) [Text(names['${r['type']}'] ?? '${r['type']}', style: T.body), Text('${r['n']}', style: T.num(14, w: FontWeight.w600)), Text(egp(toD(r['play'])), style: T.num(14, color: C.primary))]]),
            ])),
          ]),
        ]);
      },
    );
  }
}

class _BreakEvenView extends ConsumerStatefulWidget {
  const _BreakEvenView();
  @override
  ConsumerState<_BreakEvenView> createState() => _BreakEvenViewState();
}

class _BreakEvenViewState extends ConsumerState<_BreakEvenView> {
  final _rent = TextEditingController(text: Settings.get('be_rent'));
  final _power = TextEditingController(text: Settings.get('be_power'));
  final _net = TextEditingController(text: Settings.get('be_net'));
  final _salaries = TextEditingController(text: Settings.get('be_salaries'));
  final _maint = TextEditingController(text: Settings.get('be_maint'));
  final _other = TextEditingController(text: Settings.get('be_other'));
  late final _price = TextEditingController(text: Settings.get('base_hourly'));
  final _profit = TextEditingController(text: '20');

  @override
  void dispose() {
    for (final c in [_rent, _power, _net, _salaries, _maint, _other, _price, _profit]) {
      c.dispose();
    }
    super.dispose();
  }

  double _v(TextEditingController c) => double.tryParse(c.text) ?? 0;

  Future<void> _persist() async {
    await Settings.set('be_rent', _rent.text);
    await Settings.set('be_power', _power.text);
    await Settings.set('be_net', _net.text);
    await Settings.set('be_salaries', _salaries.text);
    await Settings.set('be_maint', _maint.text);
    await Settings.set('be_other', _other.text);
  }

  @override
  Widget build(BuildContext context) {
    final devices = (ref.watch(partitionsProvider).valueOrNull ?? const []).where((p) => p['status'] != 'disabled').length;
    final fixed = _v(_rent) + _v(_power) + _v(_net) + _v(_salaries) + _v(_maint) + _v(_other);
    final r = BreakEven.calc(fixedMonthly: fixed, hourlyPrice: _v(_price), devices: devices, targetProfitPercent: _v(_profit));
    Widget f(TextEditingController c, String l) => SizedBox(width: 240, child: PHField(controller: c, label: l, number: true, onChanged: (_) {
          setState(() {});
          _persist();
        }));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Glass(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('المصروفات الثابتة الشهرية', style: T.h3),
          const SizedBox(height: 16),
          Wrap(spacing: 14, runSpacing: 14, children: [
            f(_rent, 'الإيجار'),
            f(_power, 'الكهرباء'),
            f(_net, 'الإنترنت'),
            f(_salaries, 'الرواتب'),
            f(_maint, 'الصيانة'),
            f(_other, 'مصروفات ثابتة أخرى'),
            f(_price, 'سعر ساعة اللعب'),
            f(_profit, 'هامش الربح المستهدف %'),
          ]),
        ]),
      ),
      const SizedBox(height: 22),
      Wrap(spacing: 18, runSpacing: 18, children: [
        SizedBox(width: 270, child: StatTile(label: 'نقطة التعادل الشهرية', icon: Icons.flag_rounded, color: C.primary, value: Text(egp(r.monthlyBreakEven), style: T.num(26)))),
        SizedBox(width: 270, child: StatTile(label: 'ساعات لعب مطلوبة يوميًا', icon: Icons.schedule_rounded, color: C.primary, value: Text(num2(double.parse(r.hoursPerDay.toStringAsFixed(1))), style: T.num(26)))),
        SizedBox(width: 270, child: StatTile(label: 'ساعات تشغيل لكل جهاز يوميًا', icon: Icons.sports_esports_rounded, color: C.primary, value: Text(num2(double.parse(r.hoursPerDevicePerDay.toStringAsFixed(1))), style: T.num(26)), foot: 'على $devices جهاز')),
        SizedBox(width: 270, child: StatTile(label: 'الإيراد المستهدف', icon: Icons.track_changes_rounded, color: C.success, value: Text(egp(r.targetRevenue), style: T.num(26)), foot: 'التعادل + ${num2(_v(_profit))}%')),
      ]),
      const SizedBox(height: 18),
      Row(children: [
        const Icon(Icons.info_outline_rounded, color: C.warning, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text('نتائج الحاسبة تقديرية وتعتمد على البيانات المدخلة.', style: T.small.copyWith(color: C.warning))),
      ]),
    ]);
  }
}

