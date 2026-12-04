import 'dart:async';

import 'package:flutter/material.dart';

import '../app_constants.dart';

/// اتجاه دخول العنصر في الحركة المتدرجة.
enum StaggerDirection {
  /// العنصر ينزلق من أعلى إلى أسفل.
  down,

  /// العنصر ينزلق من أسفل إلى أعلى.
  up,
}

/// عنصر يدخل بحركة متدرجة: تلاشٍ وانزلاق متأخر حسب ترتيبه في القائمة.
///
/// الحركة تلعب مرة واحدة فقط عند أول بناء للعنصر؛ التمرير بعيدًا
/// والعودة لا يعيدها أبدًا — العنصر يبقى حيًا بعد بنائه.
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.direction = StaggerDirection.down,
    this.duration = AppConstants.staggerDuration,
    this.spacing = AppConstants.staggerSpacing,
    this.slideFraction = 0.14,
  });

  final Widget child;
  final int index;
  final StaggerDirection direction;
  final Duration duration;
  final Duration spacing;
  final double slideFraction;

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  Timer? _timer;

  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
  );

  late final Animation<Offset> _slide = Tween<Offset>(
    begin: Offset(
      0,
      widget.direction == StaggerDirection.down
          ? -widget.slideFraction
          : widget.slideFraction,
    ),
    end: Offset.zero,
  ).animate(
    CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
  );

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final index = widget.index > AppConstants.staggerMaxIndex
        ? AppConstants.staggerMaxIndex
        : widget.index;
    final delay = widget.spacing * index;
    if (delay == Duration.zero) {
      _controller.forward();
    } else {
      _timer = Timer(delay, () {
        if (mounted) {
          _controller.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}
