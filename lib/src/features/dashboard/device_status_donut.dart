import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/app_colors.dart';

/// بطاقة «حالة الأجهزة» — دونات بألوان الحالات الأربع مع وسيلة الإيضاح
/// والعدد لكل حالة، والنسبة في المنتصف هي نسبة الإشغال.
/// كل الأرقام حقيقية من قاعدة البيانات.
class DeviceStatusDonut extends StatelessWidget {
  const DeviceStatusDonut({
    super.key,
    required this.available,
    required this.running,
    required this.maintenance,
    required this.disabled,
    required this.occupancyPercent,
  });

  final int available;
  final int running;
  final int maintenance;
  final int disabled;
  final double occupancyPercent;

  @override
  Widget build(BuildContext context) {
    final total = available + running + maintenance + disabled;
    final segments = <_Segment>[
      _Segment(
        fraction: total == 0 ? 0 : available / total,
        color: AppColors.success,
      ),
      _Segment(
        fraction: total == 0 ? 0 : running / total,
        color: AppColors.primary,
      ),
      _Segment(
        fraction: total == 0 ? 0 : maintenance / total,
        color: AppColors.warning,
      ),
      _Segment(
        fraction: total == 0 ? 0 : disabled / total,
        color: AppColors.danger,
      ),
    ];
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
          const Text(
            'حالة الأجهزة',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  children: <Widget>[
                    _LegendRow(
                      color: AppColors.success,
                      label: 'متاح',
                      count: available,
                    ),
                    const SizedBox(height: 8),
                    _LegendRow(
                      color: AppColors.primary,
                      label: 'قيد التشغيل',
                      count: running,
                    ),
                    const SizedBox(height: 8),
                    _LegendRow(
                      color: AppColors.warning,
                      label: 'صيانة',
                      count: maintenance,
                    ),
                    const SizedBox(height: 8),
                    _LegendRow(
                      color: AppColors.danger,
                      label: 'معطل',
                      count: disabled,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 118,
                height: 118,
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 800),
                  curve: Curves.easeOut,
                  builder: (context, progress, child) {
                    return CustomPaint(
                      painter: _DonutPainter(
                        segments: segments,
                        progress: progress,
                      ),
                      child: Center(
                        child: Text(
                          '${occupancyPercent.toStringAsFixed(0)}%',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.count,
  });

  final Color color;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        Text(
          count.toString(),
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _Segment {
  const _Segment({required this.fraction, required this.color});

  final double fraction;
  final Color color;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.segments, required this.progress});

  final List<_Segment> segments;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const strokeWidth = 15.0;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: math.min(size.width, size.height) / 2 - strokeWidth / 2,
    );
    final trackPaint = Paint()
      ..color = AppColors.outline.withOpacity(0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, 2 * math.pi, false, trackPaint);

    var start = -math.pi / 2;
    for (final segment in segments) {
      if (segment.fraction <= 0) {
        continue;
      }
      final sweep = segment.fraction * 2 * math.pi * progress;
      final paint = Paint()
        ..color = segment.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.segments != segments;
  }
}
