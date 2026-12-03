import 'package:flutter/material.dart';

import '../../core/app_colors.dart';

/// بطاقة «أعلى أوقات الإشغال» — أعمدة عمليات اليوم كل ساعتين (12 عمودًا)
/// تنمو من الأسفل إلى الأعلى واحدًا بعد الآخر، مع شارة فترة الذروة.
/// الأرقام حقيقية من فواتير وجلسات اليوم.
class OccupancyBarChart extends StatefulWidget {
  const OccupancyBarChart({super.key, required this.buckets});

  /// 12 عددًا — عمليات كل ساعتين بدءًا من 00:00.
  final List<int> buckets;

  @override
  State<OccupancyBarChart> createState() => _OccupancyBarChartState();
}

class _OccupancyBarChartState extends State<OccupancyBarChart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final buckets = widget.buckets;
    final maxValue = buckets.fold<int>(0, (a, b) => a > b ? a : b);
    final total = buckets.fold<int>(0, (a, b) => a + b);
    final peakShare = total == 0
        ? null
        : (maxValue / total * 100).toStringAsFixed(0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Text(
                'أعلى أوقات الإشغال',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              if (peakShare != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.success.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'الذروة $peakShare%',
                    style: const TextStyle(
                      color: AppColors.success,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 118,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                for (var i = 0; i < buckets.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: 5),
                  Expanded(
                    child: _Bar(
                      fraction:
                          maxValue == 0 ? 0 : buckets[i] / maxValue,
                      delay: i * 0.035,
                      controller: _controller,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          // تسمية واحدة كل عمودين — كل تسمية بعرض عمودين فلا تلتف أبدًا.
          Row(
            children: <Widget>[
              for (var i = 0; i < 6; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 5),
                Expanded(
                  flex: 2,
                  child: Text(
                    _hourLabel(i * 2),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: const TextStyle(
                      color: AppColors.textDisabled,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static String _hourLabel(int bucket) {
    const labels = <String>[
      '12AM',
      '',
      '4AM',
      '',
      '8AM',
      '',
      '12PM',
      '',
      '4PM',
      '',
      '8PM',
      '',
    ];
    return labels[bucket];
  }
}

/// عمود واحد ينمو من الأسفل بتأخير بسيط عن سابقه.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.fraction,
    required this.delay,
    required this.controller,
  });

  final double fraction;
  final double delay;
  final Animation<double> controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final t = Interval(
          delay,
          (delay + 0.55).clamp(0.0, 1.0),
          curve: Curves.easeOut,
        ).transform(controller.value);
        final heightFactor = (fraction * t).clamp(0.03, 1.0);
        return Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            heightFactor: heightFactor,
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: AppColors.primaryGradient,
                ),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        );
      },
    );
  }
}
