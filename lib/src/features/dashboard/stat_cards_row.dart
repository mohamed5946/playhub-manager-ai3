import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/utils/money.dart';
import 'dashboard_controller.dart';

/// صف الكروت الملوّنة الأربع في لوحة التحكم — مثل الصورة المرجعية:
/// الجلسات النشطة (أزرق)، إيرادات اليوم (أخضر)، المبيعات الإضافية
/// (كهرماني)، صافي الربح المتوقع (بنفسجي). كل الأرقام حقيقية من قاعدة
/// البيانات، والأرقام تعدّ تصاعديًا عند ظهورها، ونسبة التغيّر مقارنة بأمس
/// تظهر فقط عندما توجد بيانات أمس.
class StatCardsRow extends StatelessWidget {
  const StatCardsRow({
    super.key,
    required this.stats,
    required this.expectedProfit,
  });

  final DashboardStats stats;
  final int expectedProfit;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cards = <Widget>[
      _StatCard(
        label: 'الجلسات النشطة',
        value: stats.activeSessions,
        format: (value) => value.toString(),
        icon: Icons.sports_esports_outlined,
        color: AppColors.primary,
        caption: 'من ${stats.totalPartitions} أجهزة',
        changePercent: _changePercent(
          stats.todayInvoices,
          stats.yesterdayInvoices,
        ),
      ),
      _StatCard(
        label: 'إيرادات اليوم',
        value: stats.todayRevenue,
        format: Money.format,
        icon: Icons.payments_outlined,
        color: AppColors.success,
        caption: 'فواتير: ${stats.todayInvoices}',
        changePercent: _changePercent(
          stats.todayRevenue,
          stats.yesterdayRevenue,
        ),
      ),
      _StatCard(
        label: 'المبيعات الإضافية',
        value: stats.todayExtras,
        format: Money.format,
        icon: Icons.shopping_cart_outlined,
        color: AppColors.warning,
        caption: 'طلبات وإضافات اليوم',
        changePercent: _changePercent(
          stats.todayExtras,
          stats.yesterdayExtras,
        ),
      ),
      _StatCard(
        label: 'صافي الربح المتوقع',
        value: expectedProfit,
        format: Money.format,
        icon: Icons.trending_up_outlined,
        color: const Color(0xFF8B5CF6),
        caption: 'شامل الجلسات الشغالة',
        changePercent: null,
      ),
    ];

    if (width >= 1100) {
      return Row(
        children: <Widget>[
          for (var i = 0; i < cards.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: cards[i]),
          ],
        ],
      );
    }
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.9,
      children: cards,
    );
  }

  /// نسبة التغيّر مقارنة بأمس — null عندما لا توجد بيانات أمس.
  static double? _changePercent(int today, int yesterday) {
    if (yesterday <= 0) {
      return null;
    }
    return (today - yesterday) / yesterday * 100;
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.format,
    required this.icon,
    required this.color,
    required this.caption,
    required this.changePercent,
  });

  final String label;
  final int value;
  final String Function(int) format;
  final IconData icon;
  final Color color;
  final String caption;
  final double? changePercent;

  @override
  Widget build(BuildContext context) {
    final change = changePercent;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.13),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withOpacity(0.22),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 22, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                _CountUp(
                  value: value,
                  format: format,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (change != null) ...<Widget>[
                      const SizedBox(width: 6),
                      _ChangeBadge(percent: change),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// شارة نسبة التغيّر: ↑ خضراء عند الزيادة، ↓ حمراء عند النقصان.
class _ChangeBadge extends StatelessWidget {
  const _ChangeBadge({required this.percent});

  final double percent;

  @override
  Widget build(BuildContext context) {
    final up = percent >= 0;
    final color = up ? AppColors.success : AppColors.danger;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '${up ? '↑' : '↓'} ${percent.abs().toStringAsFixed(0)}%',
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// رقم يعدّ تصاعديًا من القيمة السابقة إلى الجديدة — بلا قفزات.
class _CountUp extends StatefulWidget {
  const _CountUp({
    required this.value,
    required this.format,
    required this.style,
  });

  final int value;
  final String Function(int) format;
  final TextStyle style;

  @override
  State<_CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<_CountUp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<int> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _animation = IntTween(begin: 0, end: widget.value).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _CountUp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _animation = IntTween(begin: oldWidget.value, end: widget.value)
          .animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeOut),
      );
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) => Text(
        widget.format(_animation.value),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      ),
    );
  }
}
