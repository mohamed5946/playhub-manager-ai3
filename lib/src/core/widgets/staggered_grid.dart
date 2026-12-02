import 'package:flutter/material.dart';

import '../app_constants.dart';
import 'staggered_entrance.dart';

/// شبكة تدخل بطاقاتها بحركة متدرجة بترتيب القراءة، وتعيد الحركة
/// عند تغيّر اتجاه التمرير (نزولًا أو طلوعًا).
class StaggeredGrid extends StatefulWidget {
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
  final double aspectRatio;
  final ScrollController? controller;

  @override
  State<StaggeredGrid> createState() => _StaggeredGridState();
}

class _StaggeredGridState extends State<StaggeredGrid> {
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

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      controller: _controller,
      padding: widget.padding,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: widget.crossAxisCount,
        childAspectRatio: widget.aspectRatio,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemCount: widget.itemCount,
      itemBuilder: (context, index) => StaggeredEntrance(
        key: ValueKey<String>('grid-$_cycle-$index'),
        index: index,
        direction: _direction,
        duration: widget.duration,
        spacing: widget.spacing,
        child: widget.itemBuilder(context, index),
      ),
    );
  }
}
