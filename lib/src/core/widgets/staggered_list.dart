import 'package:flutter/material.dart';

import '../app_constants.dart';
import 'staggered_entrance.dart';

/// قائمة تدخل عناصرها بحركة متدرجة، وتعيد الحركة فعليًا لكل عنصر.
///
/// القائمة مبنية بـ `ListView.builder` — فالعنصر الذي يخرج من الشاشة
/// يُحذف من الذاكرة، ولما يرجع ينبني من جديد وتبدأ حركته من الأول.
///-detecting اتجاه التمرير يغيّر جهة الانزلاق بين الأعلى والأسفل.
class StaggeredListView extends StatefulWidget {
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

  @override
  State<StaggeredListView> createState() => _StaggeredListViewState();
}

class _StaggeredListViewState extends State<StaggeredListView> {
  late final ScrollController _controller =
      widget.controller ?? ScrollController();

  bool _ownsController = false;

  int _cycle = 0;

  StaggerDirection _direction = StaggerDirection.down;

  double _lastOffset = 0;

  double _travel = 0;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _direction = widget.initialDirection;
    _controller.addListener(_onScroll);
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _onScroll() {
    if (!_controller.hasClients) {
      return;
    }
    final offset = _controller.offset;
    final delta = offset - _lastOffset;
    _lastOffset = offset;
    if (delta.abs() < 0.5) {
      return;
    }
    final next = delta > 0 ? StaggerDirection.down : StaggerDirection.up;
    if (next == _direction) {
      _travel = 0;
      return;
    }
    _travel += delta.abs();
    if (_travel >= 56) {
      _travel = 0;
      setState(() {
        _direction = next;
        _cycle += 1;
      });
    }
  }

  /// عدد المواضع في القائمة: عنصر لكل بند + فاصل بين البنود.
  int get _slotCount {
    if (widget.itemCount <= 0) {
      return 0;
    }
    if (widget.separatorBuilder == null) {
      return widget.itemCount;
    }
    return widget.itemCount * 2 - 1;
  }

  /// يبني موضعًا واحدًا: العنصر نفسه أو الفاصل بين عنصرين.
  Widget _buildSlot(BuildContext context, int slot) {
    if (widget.separatorBuilder == null) {
      return _entrance(context, slot);
    }
    if (slot.isEven) {
      return _entrance(context, slot ~/ 2);
    }
    return widget.separatorBuilder!(context);
  }

  /// عنصر واحد داخل الحركة المتدرجة — المفتاح يتغير مع كل دورة حركة
  /// فيُعاد بناء العنصر وتبدأ حركته من الأول.
  Widget _entrance(BuildContext context, int index) {
    return StaggeredEntrance(
      key: ValueKey<String>('stagger-$_cycle-$index'),
      index: index,
      direction: _direction,
      duration: widget.duration,
      spacing: widget.spacing,
      child: widget.itemBuilder(context, index),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: _controller,
      padding: widget.padding,
      physics: widget.physics,
      shrinkWrap: widget.shrinkWrap,
      itemCount: _slotCount,
      itemBuilder: _buildSlot,
    );
  }
}
