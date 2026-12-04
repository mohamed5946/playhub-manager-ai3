import 'package:flutter/material.dart';

import '../app_constants.dart';
import 'staggered_entrance.dart';

/// قائمة تدخل عناصرها بحركة متدرجة مرة واحدة عند أول ظهور.
///
/// الحركة لا تُعاد أبدًا: لا عند تغيّر اتجاه التمرير ولا عند عودة
/// العنصر إلى الشاشة — كل عنصر يبقى حيًا بعد بنائه الأول، فيدخل
/// التمرير بلا أي إحساس بإعادة التحميل.
class StaggeredListView extends StatelessWidget {
  const StaggeredListView({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.padding,
    this.initialDirection = StaggerDirection.down,
    this.spacing = AppConstants.staggerSpacing,
    this.duration = AppConstants.staggerDuration,
    this.controller,
    this.physics,
    this.shrinkWrap = false,
    this.separatorBuilder,
  });

  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final EdgeInsetsGeometry? padding;
  final StaggerDirection initialDirection;
  final Duration spacing;
  final Duration duration;
  final ScrollController? controller;
  final ScrollPhysics? physics;
  final bool shrinkWrap;
  final WidgetBuilder? separatorBuilder;

  /// عدد المواضع في القائمة: عنصر لكل بند + فاصل بين البنود.
  int get _slotCount {
    if (itemCount <= 0) {
      return 0;
    }
    if (separatorBuilder == null) {
      return itemCount;
    }
    return itemCount * 2 - 1;
  }

  /// يبني موضعًا واحدًا: العنصر نفسه أو الفاصل بين عنصرين.
  Widget _buildSlot(BuildContext context, int slot) {
    if (separatorBuilder == null) {
      return _entrance(context, slot);
    }
    if (slot.isEven) {
      return _entrance(context, slot ~/ 2);
    }
    return separatorBuilder!(context);
  }

  /// عنصر واحد داخل الحركة المتدرجة — مفتاح ثابت لكل موضع،
  /// فالحركة تلعب مرة واحدة عند أول بناء ولا تُعاد.
  Widget _entrance(BuildContext context, int index) {
    return StaggeredEntrance(
      key: ValueKey<String>('stagger-$index'),
      index: index,
      direction: initialDirection,
      duration: duration,
      spacing: spacing,
      child: itemBuilder(context, index),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: controller,
      padding: padding,
      physics: physics,
      shrinkWrap: shrinkWrap,
      itemCount: _slotCount,
      itemBuilder: _buildSlot,
    );
  }
}
