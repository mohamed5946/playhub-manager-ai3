import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';

/// نوع التنبيه — يحدد الأيقونة ولون الحدّ.
enum AppToastType { success, info, warning, error }

/// تنبيه بأسلوب ويندوز: بطاقة زجاجية صغيرة تنزلق من أعلى النافذة
/// وتختفي وحدها بعد بضع ثوانٍ، مع زر إغلاق.
///
/// الموضع: أعلى اليسار (فيزيائيًا) — القايمة الجانبية على اليمين،
///
/// فالركن الأيسر هو البعيد عنها ولا يغطيها التنبيه أبدًا. لا شريط
/// سفلي داخل البرنامج: التنبيهات طبقة فوقية (Overlay) لا Scaffold.
///
/// يعمل من أي سياق فيه Overlay — لا يحتاج Scaffold — فيُستدعى
/// بنفس الأماكن التي كان يُستدعى فيها SnackBar من قبل.
///
/// الصوت: صوت تنبيه النظام عبر `SystemSound.alert` — على ويندوز
/// يحوّله المُضمّن إلى صوت تنبيه النظام؛ إن لم يدعمه المُضمّن
/// فالاستدعاء صامت بلا خطأ (يُلتقط الاستثناء ويُتجاهل). لا ملف
/// صوت مضمّن ولا اعتماد صوتي ثقيل من أجل تنبيه قصير.
Future<void> showToast(
  BuildContext context,
  String message, {
  AppToastType type = AppToastType.info,
  Duration duration = const Duration(seconds: 4),
}) async {
  // صوت تنبيه نظام قصير — صامت بلا خطأ حيث لا يدعمه المُضمّن.
  unawaited(_playNotificationSound());

  final overlay = Overlay.of(context, rootOverlay: true);
  _hideCurrentToast();
  final entry = OverlayEntry(
    builder: (context) => _ToastCard(
      message: message,
      type: type,
      duration: duration,
      onDismissed: () {
        if (_currentEntry != null) {
          _currentEntry!.remove();
          _currentEntry = null;
        }
      },
    ),
  );
  _currentEntry = entry;
  overlay.insert(entry);
}

OverlayEntry? _currentEntry;

void _hideCurrentToast() {
  _currentEntry?.remove();
  _currentEntry = null;
}

Future<void> _playNotificationSound() async {
  try {
    await SystemSound.play(SystemSoundType.alert);
  } catch (_) {
    // لا صوت حيث لا يدعمه المُضمّن (الصوت اختياري — التنبيه بصري أولًا).
  }
}

/// بطاقة التنبيه نفسها: انزلاق + تلاشٍ عند الدخول والخروج.
class _ToastCard extends StatefulWidget {
  const _ToastCard({
    required this.message,
    required this.type,
    required this.duration,
    required this.onDismissed,
  });

  final String message;
  final AppToastType type;
  final Duration duration;
  final VoidCallback onDismissed;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;
  Timer? _timer;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.6),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _fade = Tween<double>(begin: 0, end: 1).animate(_controller);
    _controller.forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_dismissed || !mounted) {
      return;
    }
    _dismissed = true;
    _timer?.cancel();
    await _controller.reverse();
    widget.onDismissed();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color accent;
    final IconData icon;
    switch (widget.type) {
      case AppToastType.success:
        accent = AppColors.success;
        icon = Icons.check_circle_outline;
      case AppToastType.warning:
        accent = AppColors.warning;
        icon = Icons.warning_amber_outlined;
      case AppToastType.error:
        accent = AppColors.danger;
        icon = Icons.error_outline;
      case AppToastType.info:
        accent = AppColors.accent;
        icon = Icons.info_outline;
    }
    // أعلى اليسار فيزيائيًا — بعيدًا عن القايمة الجانبية اليمنى.
    return Positioned(
      top: 16,
      left: 16,
      child: SlideTransition(
        position: _slide,
        child: FadeTransition(
          opacity: _fade,
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints:
                  const BoxConstraints(maxWidth: 380, minWidth: 260),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated.withOpacity(0.96),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent.withOpacity(0.65)),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withOpacity(0.45),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                  BoxShadow(
                    color: accent.withOpacity(0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(icon, size: 20, color: accent),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      widget.message,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: _dismiss,
                    borderRadius: BorderRadius.circular(12),
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(
                        Icons.close,
                        size: 16,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
