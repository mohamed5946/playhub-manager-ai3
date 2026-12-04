import 'package:flutter/material.dart';

import '../app_constants.dart';
import 'staggered_entrance.dart';

/// شبكة تدخل بطاقاتها بحركة متدرجة بترتيب القراءة، مرة واحدة
/// عند أول ظهور — التمرير في أي اتجاه لا يعيد الحركة أبدًا.
///
/// الخلايا بلا نسبة أبعاد ثابتة: كل بطاقة تأخذ ارتفاع محتواها،
/// فلا يقصّ المحتوى أبدًا مهما كبّر المستخدم الخط.
class StaggeredGrid extends StatelessWidget {
  const StaggeredGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    required this.crossAxisCount,
    this.spacing = AppConstants.staggerSpacing,
    this.duration = AppConstants.staggerDuration,
    this.padding = EdgeInsets.zero,
    this.aspectRatio = 1.35,
    this.controller,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final int crossAxisCount;
  final Duration spacing;
  final Duration duration;
  final EdgeInsetsGeometry padding;

  /// محفوظ للتوافق مع المواقع القديمة — لم يعد يحدّد ارتفاع الخلية.
  final double aspectRatio;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final horizontalPadding = padding.resolve(TextDirection.ltr).horizontal;
        final spacingTotal = 14.0 * (crossAxisCount - 1);
        final cardWidth = (available - horizontalPadding - spacingTotal) /
            crossAxisCount;
        return SingleChildScrollView(
          controller: controller,
          padding: padding,
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: <Widget>[
              for (var index = 0; index < itemCount; index++)
                SizedBox(
                  width: cardWidth,
                  child: StaggeredEntrance(
                    key: ValueKey<String>('stagger-grid-$index'),
                    index: index,
                    direction: StaggerDirection.down,
                    duration: duration,
                    spacing: spacing,
                    child: itemBuilder(context, index),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
