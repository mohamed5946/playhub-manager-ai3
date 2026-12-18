import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/maintenance_repo.dart';
import '../../repos/product_repo.dart';
import '../../repos/report_repo.dart';
import '../../repos/session_repo.dart';
import '../../repos/shift_repo.dart';
import '../../services/export_service.dart';
import '../stations/session_dialogs.dart' show ChoiceChipX;
import '../tournaments/tournaments_screen.dart' show modeLabel, statusLabel;

class _Data {
  final List<String> headers;
  final List<List<Object?>> rows;
  final Summary? summary;
  const _Data(this.headers, this.rows, {this.summary});
}

/// التقارير: يومي / أسبوعي / شهري / فترة مخصصة — تصدير CSV و PDF (القسم 11.4)
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _period = 'day';
  DateTimeRange? _custom;
  String _report = 'summary';

  static const _reports = <(String, String)>[
    ('summary', 'ملخص مالي'),
    ('daily', 'إيراد يومي'),
    ('partitions', 'لكل جهاز'),
    ('sessions', 'الجلسات وساعات اللعب'),
    ('staff', 'الموظفون'),
    ('discounts', 'الخصومات والاستردادات'),
    ('expenses', 'المصروفات'),
    ('shifts', 'الورديات والخزنة'),
    ('products', 'المنتجات والمخزون'),
    ('customers', 'العملاء والولاء'),
    ('tournaments', 'البطولات'),
    ('maintenance', 'الصيانة'),
  ];

  (int, int) _range() {
    final now = DateTime.now();
    switch (_period) {
      case 'week':
        return (startOfDay(now.subtract(const Duration(days: 6))), endOfDay(now));
      case 'month':
        return (startOfDay(DateTime(now.year, now.month, 1)), endOfDay(now));
      case 'custom':
        if (_custom != null) return (startOfDay(_custom!.start), endOfDay(_custom!.end));
        return (startOfDay(now), endOfDay(now));
      default:
        return (startOfDay(now), endOfDay(now));
    }
  }

  Future<_Data> _load() async {
    final (f, t) = _range();
    switch (_report) {
      case 'daily':
        final r = await ReportRepo.revenueByDay(f, t);
        return _Data(['اليوم', 'الفواتير', 'وقت اللعب', 'المنتجات', 'الإيراد'], [for (final x in r) [fmtIsoDay('${x['day']}'), x['n'], egp(toD(x['play'])), egp(toD(x['items'])), egp(toD(x['revenue']))]]);
      case 'partitions':
        final r = await ReportRepo.revenueByPartition(f, t);
        return _Data(['الغرفة / الجهاز', 'الجلسات', 'ساعات اللعب', 'الإيراد'], [for (final x in r) [x['name'], x['sessions'], fmtMinutes(toI(x['minutes'])), egp(toD(x['revenue']))]]);
      case 'sessions':
        final r = await SessionRepo.sessionHistory(fromMs: f, toMs: t);
        return _Data(['البداية', 'الغرفة', 'النوع', 'العميل', 'المدة', 'المبلغ'], [for (final x in r) [fmtDateTime(toI(x['start_ts'])), x['partition_name'], SType.label('${x['type']}'), x['customer_name'] ?? '-', fmtMinutes(toI(x['billed_minutes'])), egp(toD(x['play_amount']))]]);
      case 'staff':
        final r = await ReportRepo.byStaff(f, t);
        return _Data(['الموظف', 'الفواتير', 'الإيراد', 'الخصومات', 'الاستردادات'], [for (final x in r) [x['username'], x['invoices'], egp(toD(x['revenue'])), egp(toD(x['discounts'])), egp(toD(x['refunds']))]]);
      case 'discounts':
        final r = await ReportRepo.discountsReport(f, t);
        final s = await ReportRepo.summary(f, t);
        return _Data(['فاتورة', 'الوقت', 'الخصم', 'السبب', 'بواسطة'], [
          for (final x in r) ['#${x['id']}', fmtDateTime(toI(x['created_at'])), egp(toD(x['discount'])), x['discount_reason'] ?? '', x['username']],
          ['', 'إجمالي الاستردادات', egp(s.refunds), '', ''],
        ]);
      case 'expenses':
        final r = await ReportRepo.expenses(f, t);
        return _Data(['الوقت', 'البيان', 'المبلغ', 'بواسطة'], [for (final x in r) [fmtDateTime(toI(x['ts'])), x['note'] ?? '', egp(toD(x['amount'])), x['username']]]);
      case 'shifts':
        final r = await ShiftRepo.history();
        return _Data(['الموظف', 'الفتح', 'الإغلاق', 'المتوقع', 'الفعلي', 'الفرق'], [for (final x in r) [x['username'], fmtDateTime(toI(x['open_ts'])), x['close_ts'] == null ? 'مفتوحة' : fmtDateTime(toI(x['close_ts'])), x['expected'] == null ? '-' : egp(toD(x['expected'])), x['actual'] == null ? '-' : egp(toD(x['actual'])), x['difference'] == null ? '-' : egp(toD(x['difference']))]]);
      case 'products':
        final r = await ProductRepo.salesReport(f, t);
        return _Data(['المنتج', 'الكمية', 'الإيراد', 'التكلفة', 'الهامش'], [for (final x in r) [x['name'], num2(toD(x['qty'])), egp(toD(x['revenue'])), egp(toD(x['cost'])), egp(toD(x['revenue']) - toD(x['cost']))]]);
      case 'customers':
        final r = await ReportRepo.topCustomers(f, t);
        return _Data(['العميل', 'الهاتف', 'الفواتير', 'الإنفاق', 'نقاط الولاء'], [for (final x in r) [x['name'], x['phone'] ?? '-', x['invoices'], egp(toD(x['spent'])), x['loyalty_points']]]);
      case 'tournaments':
        final r = await ReportRepo.tournamentsReport();
        return _Data(['البطولة', 'النمط', 'الحالة', 'اللاعبون', 'الرسوم المحصلة', 'الفائز'], [for (final x in r) [x['name'], modeLabel('${x['mode']}'), statusLabel('${x['status']}'), x['players'], egp(toD(x['fees'])), x['winner'] ?? '-']]);
      case 'maintenance':
        final r = await MaintenanceRepo.tickets();
        return _Data(['الجهاز / الدراع', 'النوع', 'الحالة', 'الفني', 'التكلفة'], [for (final x in r) [x['controller_code'] != null ? 'يد التحكم ${x['controller_code']}' : (x['partition_name'] ?? '-'), x['kind'], x['status'] == 'open' ? 'مفتوحة' : 'مُغلقة', x['technician'] ?? '-', egp(toD(x['cost']))]]);
      default:
        final s = await ReportRepo.summary(f, t);
        return _Data(['البند', 'القيمة'], [
          ['عدد الفواتير', s.invoices],
          ['إيراد وقت اللعب', egp(s.play)],
          ['إيراد المنتجات', egp(s.items)],
          ['الخصومات', egp(s.discounts)],
          ['الاستردادات', egp(s.refunds)],
          ['صافي الإيراد', egp(s.revenue)],
          ['المصروفات', egp(s.expenses)],
          ['صافي بعد المصروفات', egp(s.net)],
          ['نقدي', egp(s.cash)],
          ['إلكتروني', egp(s.electronic)],
          ['من الرصيد', egp(s.balance)],
          ['متوسط الفاتورة', egp(s.avgInvoice)],
        ], summary: s);
    }
  }

  String get _title => _reports.firstWhere((r) => r.$1 == _report).$2;

  @override
  Widget build(BuildContext context) {
    ref.watch(revisionProvider);
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('التقارير', actions: [
          Seg<String>(items: const [('day', 'اليوم'), ('week', 'أسبوع'), ('month', 'شهر'), ('custom', 'مخصص')], value: _period, onChanged: (v) async {
            if (v == 'custom') {
              final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)), locale: const Locale('ar', 'EG'));
              if (r == null) return;
              _custom = r;
            }
            setState(() => _period = v);
          }),
        ]),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final r in _reports) ...[ChoiceChipX(r.$2, selected: _report == r.$1, onTap: () => setState(() => _report = r.$1)), const SizedBox(width: 8)],
          ]),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: FutureBuilder<_Data>(
            key: ValueKey('$_report$_period${_custom?.start}'),
            future: _load(),
            builder: (c, s) {
              if (s.hasError) return EmptyState(icon: Icons.error_rounded, title: 'تعذر إنشاء التقرير', hint: '${s.error}');
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              final d = s.data!;
              return SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (d.summary != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Wrap(spacing: 18, runSpacing: 18, children: [
                        _tile(0, 'صافي الإيراد', d.summary!.revenue, Icons.payments_rounded, C.primary),
                        _tile(1, 'المصروفات', d.summary!.expenses, Icons.north_east_rounded, C.danger),
                        _tile(2, 'الصافي', d.summary!.net, Icons.trending_up_rounded, d.summary!.net >= 0 ? C.success : C.danger),
                      ]),
                    ),
                  Row(children: [
                    Expanded(child: Text(_title, style: T.h3)),
                    PHButton('CSV', icon: Icons.table_chart_rounded, kind: BtnKind.soft, onTap: () async {
                      final p = await ExportService.csv(_report, d.headers, d.rows);
                      if (context.mounted) toast(context, 'تم الحفظ: $p');
                      await ExportService.open(p);
                    }),
                    const SizedBox(width: 8),
                    PHButton('طباعة / PDF', icon: Icons.picture_as_pdf_rounded, kind: BtnKind.soft, onTap: () async {
                      final (f, t) = _range();
                      final p = await ExportService.printable(_title, d.headers, d.rows, subtitle: '${fmtDate(f)} → ${fmtDate(t)}');
                      await ExportService.open(p);
                    }),
                  ]),
                  const SizedBox(height: 12),
                  PHTable(headers: d.headers, rows: [for (final r in d.rows) [for (int ci = 0; ci < r.length; ci++) ci == 0 ? NameText('${r[ci] ?? ''}', style: T.small.copyWith(color: C.text)) : Text('${r[ci] ?? ''}', style: T.small.copyWith(color: C.text), softWrap: true)]]),
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _tile(int i, String l, double v, IconData ic, Color c) => Staggered(index: i, child: SizedBox(width: 260, child: StatTile(label: l, icon: ic, color: c, value: CountUp(value: v, style: T.num(28), format: egp))));
}
