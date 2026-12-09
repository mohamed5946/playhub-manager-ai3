import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../providers.dart';
import '../../repos/session_repo.dart';
import '../../services/pricing.dart';

/// المبلغ اللحظي لجلسة جارية (أو النهائي إن كانت منتهية).
double liveAmount(Map<String, Object?> s, int now) {
  if (s['status'] == 'ended' || s['status'] == 'paid') return toD(s['play_amount']);
  final policy = PricingPolicy.decode(s['policy_snapshot'] as String);
  final hourly = toD(s['hourly_snapshot']);
  final secs = SessionRepo.elapsedOf(s, now);
  var billed = Pricing.billedMinutes(secs, policy);
  switch (s['type']) {
    case SType.fixed:
      // مثل end(): الأساسي = المدة المخططة، وأي زيادة بلوكات 15 دقيقة.
      final planned = toI(s['planned_minutes']);
      final elapsedMin = secs ~/ 60;
      final base = Pricing.playAmount(planned, hourly, const PricingPolicy());
      if (elapsedMin > planned) {
        return base + Pricing.overtimeAmount(overtimeMinutes: elapsedMin - planned, hourlyEgp: hourly);
      }
      return base;
    case SType.package:
      return 0;
    default:
      return Pricing.playAmount(billed, hourly, policy);
  }
}

/// عدّاد حي: يشترك بنبضة الثانية وحده فلا تُعاد رسم الشاشة كلها.
class LiveTimer extends ConsumerWidget {
  final Map<String, Object?> session;
  final double size;
  final bool countdown;
  const LiveTimer({super.key, required this.session, this.size = 44, this.countdown = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(tickProvider).valueOrNull ?? DateTime.now().millisecondsSinceEpoch;
    final elapsed = SessionRepo.elapsedOf(session, now);
    final paused = session['status'] == 'paused';
    final ended = session['status'] == 'ended';
    var shown = elapsed;
    var color = paused ? C.amber : (ended ? C.text2 : C.text);
    if (countdown && session['type'] == SType.fixed && !ended) {
      final left = toI(session['planned_minutes']) * 60 - elapsed;
      shown = left < 0 ? -left : left;
      if (left <= 0) {
        color = C.red;
      } else if (left <= 300) {
        color = C.amber;
      }
    }
    return Text(fmtClock(shown), style: T.num(size, color: color));
  }
}

class LiveAmount extends ConsumerWidget {
  final Map<String, Object?> session;
  final double size;
  final Color color;
  const LiveAmount({super.key, required this.session, this.size = 22, this.color = C.cyan});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(tickProvider).valueOrNull ?? DateTime.now().millisecondsSinceEpoch;
    return Text(egp(liveAmount(session, now)), style: T.num(size, color: color));
  }
}

/// شريط تقدّم للجلسات محددة المدة
class SessionProgress extends ConsumerWidget {
  final Map<String, Object?> session;
  const SessionProgress({super.key, required this.session});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (session['type'] != SType.fixed) return const SizedBox.shrink();
    final now = ref.watch(tickProvider).valueOrNull ?? DateTime.now().millisecondsSinceEpoch;
    final total = toI(session['planned_minutes']) * 60;
    final f = total == 0 ? 0.0 : (SessionRepo.elapsedOf(session, now) / total).clamp(0.0, 1.0);
    final c = f >= 1 ? C.red : (f > .85 ? C.amber : C.cyan);
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: LinearProgressIndicator(
        value: f,
        minHeight: 6,
        backgroundColor: Colors.white.withOpacity(.08),
        valueColor: AlwaysStoppedAnimation(c),
      ),
    );
  }
}
