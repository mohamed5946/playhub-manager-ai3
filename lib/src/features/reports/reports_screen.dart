import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/stat_tile.dart';
import '../../providers.dart';

/// شاشة التقارير — إيراد الفترة وعدد الفواتير ومتوسط الفاتورة،
/// رسم بياني يومي، وأكثر المنتجات مبيعًا — كلها من جداول البرنامج.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(_reportProvider(_days));

    return AppBackground(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Expanded(
                  child: SectionHeader(
                    title: 'التقارير',
                    icon: Icons.bar_chart_outlined,
                  ),
                ),
                SegmentedButton<int>(
                  segments: const <ButtonSegment<int>>[
                    ButtonSegment<int>(value: 1, label: Text('اليوم')),
                    ButtonSegment<int>(value: 7, label: Text('7 أيام')),
                    ButtonSegment<int>(value: 30, label: Text('30 يوم')),
                  ],
                  selected: <int>{_days},
                  onSelectionChanged: (selection) =>
                      setState(() => _days = selection.first),
                ),
              ],
            ),
            const SizedBox(height: 16),
            report.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(),
                ),
              ),
              error: (error, stack) => EmptyState(
                icon: Icons.error_outline,
                title: 'تعذّر تحميل التقرير',
                message: error.toString(),
              ),
              data: (data) => _ReportBody(data: data, days: _days),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportBody extends StatelessWidget {
  const _ReportBody({required this.data, required this.days});

  final ReportData data;
  final int days;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1100 ? 3 : (width >= 700 ? 2 : 1);
    final average = data.invoiceCount == 0
        ? 0
        : data.totalRevenue ~/ data.invoiceCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.7,
          children: <Widget>[
            StatTile(
              label: 'إيراد الفترة',
              value: Money.format(data.totalRevenue),
              icon: Icons.payments_outlined,
              accent: AppColors.success,
              caption: days == 1 ? 'إيراد اليوم' : 'آخر $days يوم',
            ),
            StatTile(
              label: 'عدد الفواتير',
              value: data.invoiceCount.toString(),
              icon: Icons.receipt_long_outlined,
              accent: AppColors.primaryLight,
              caption: 'فاتورة مكتملة',
            ),
            StatTile(
              label: 'متوسط الفاتورة',
              value: Money.format(average),
              icon: Icons.trending_up_outlined,
              accent: AppColors.accent,
              caption: 'لكل فاتورة',
            ),
          ],
        ),
        const SizedBox(height: 20),
        const SectionHeader(
          title: 'الإيراد اليومي',
          icon: Icons.show_chart_outlined,
        ),
        const SizedBox(height: 10),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: SizedBox(
            height: 190,
            child: _DailyBarChart(values: data.dailyRevenue),
          ),
        ),
        const SizedBox(height: 20),
        const SectionHeader(
          title: 'أكثر المنتجات مبيعًا',
          icon: Icons.star_outline,
        ),
        const SizedBox(height: 10),
        if (data.topProducts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'لا توجد مبيعات في هذه الفترة.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textDisabled, fontSize: 13),
            ),
          )
        else
          for (final entry in data.topProducts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        entry.name,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '×${entry.quantity}',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      Money.format(entry.amount),
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// أعمدة الإيراد اليومي — ترتفع من الأسفل عند الدخول.
class _DailyBarChart extends StatelessWidget {
  const _DailyBarChart({required this.values});

  /// الإيراد بالأقروش لكل يوم — الأقدم أولًا.
  final List<int> values;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _BarChartPainter(values: values),
      child: const SizedBox.expand(),
    );
  }
}

class _BarChartPainter extends CustomPainter {
  _BarChartPainter({required this.values});

  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) {
      return;
    }
    final maxValue =
        values.fold<int>(0, (max, value) => value > max ? value : max);
    final safeMax = maxValue == 0 ? 1 : maxValue;
    final slot = size.width / values.length;
    final barWidth = (slot * 0.55).clamp(6.0, 34.0);
    final gradient = const LinearGradient(
      begin: Alignment.bottomCenter,
      end: Alignment.topCenter,
      colors: <Color>[Color(0xFF4C83F6), Color(0xFF55C8D9)],
    );

    for (var i = 0; i < values.length; i++) {
      final fraction = values[i] / safeMax;
      final barHeight = (size.height - 26) * fraction;
      final left = i * slot + (slot - barWidth) / 2;
      final top = size.height - 22 - barHeight;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, barWidth, barHeight.clamp(2.0, size.height)),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        rect,
        Paint()..shader = gradient.createShader(rect.outerRect),
      );

      // قيمة اليوم فوق العمود.
      if (values[i] > 0) {
        final label = Money.number(values[i]);
        final textPainter = TextPainter(
          text: TextSpan(
            text: label,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        textPainter.paint(
          canvas,
          Offset(left + barWidth / 2 - textPainter.width / 2, top - 14),
        );
      }
    }

    // خط القاعدة.
    canvas.drawLine(
      Offset(0, size.height - 22),
      Offset(size.width, size.height - 22),
      Paint()
        ..color = AppColors.outline
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) =>
      oldDelegate.values != values;
}

/// بيانات التقرير لفترة محددة.
class ReportData {
  const ReportData({
    required this.totalRevenue,
    required this.invoiceCount,
    required this.dailyRevenue,
    required this.topProducts,
  });

  final int totalRevenue;
  final int invoiceCount;

  /// الإيراد اليومي بالأقروش — الأقدم أولًا.
  final List<int> dailyRevenue;
  final List<TopProduct> topProducts;
}

class TopProduct {
  const TopProduct({
    required this.name,
    required this.quantity,
    required this.amount,
  });

  final String name;
  final int quantity;
  final int amount;
}

final _reportProvider =
    FutureProvider.family<ReportData, int>((Ref ref, int days) async {
  final invoicesRepo = ref.watch(invoiceRepositoryProvider);
  final ordersRepo = ref.watch(orderRepositoryProvider);
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day)
      .subtract(Duration(days: days - 1));
  final end = DateTime(now.year, now.month, now.day)
      .add(const Duration(days: 1));
  final invoices = await invoicesRepo.listRecent(limit: 500);
  final inRange = invoices
      .where((invoice) =>
          !invoice.createdAt.isBefore(start) &&
          invoice.createdAt.isBefore(end))
      .toList();

  final daily = List<int>.filled(days, 0);
  var total = 0;
  for (final invoice in inRange) {
    total += invoice.totalAmount;
    final dayIndex = invoice.createdAt
        .difference(DateTime(start.year, start.month, start.day))
        .inDays;
    if (dayIndex >= 0 && dayIndex < days) {
      daily[dayIndex] += invoice.totalAmount;
    }
  }

  final totals = <String, TopProduct>{};
  for (final invoice in inRange) {
    if (invoice.sessionId == null) {
      continue;
    }
    final items = await ordersRepo.listForSession(invoice.sessionId!);
    for (final item in items) {
      final existing = totals[item.productName];
      totals[item.productName] = TopProduct(
        name: item.productName,
        quantity: (existing?.quantity ?? 0) + item.quantity,
        amount: (existing?.amount ?? 0) + item.lineTotal,
      );
    }
  }
  final top = totals.values.toList()
    ..sort((a, b) => b.amount.compareTo(a.amount));

  return ReportData(
    totalRevenue: total,
    invoiceCount: inRange.length,
    dailyRevenue: daily,
    topProducts: top.take(5).toList(),
  );
});
