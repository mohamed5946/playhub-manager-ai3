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

/// نسبة انقضاء جلسة محددة المدة (0..1) — حساب خالص قابل للاختبار.
/// الإيقاف المؤقت لا يُحسب (elapsedOf يستبعده)، والجلسة المنتهية تقف
/// عند لحظة إنهائها، والتمديد يرفع المقام فتنخفض النسبة فورًا.
double sessionProgressFraction(Map<String, Object?> session, int nowMs) {
  if (session['type'] != SType.fixed) return 0;
  final total = toI(session['planned_minutes']) * 60;
  if (total <= 0) return 0;
  return (SessionRepo.elapsedOf(session, nowMs) / total).clamp(0.0, 1.0);
}

/// شريط تقدّم للجلسات محددة المدة (v1.3.7).
/// كان LinearProgressIndicator رفيعًا (6px) بمسار شبه شفاف على خلفية
/// صورة البطاقة، فلا يُرى امتلاؤه عمليًا ولا توجد نسبة تؤكد حركته.
/// الآن: مسار واضح، امتلاء من جهة البداية (يمين في RTL) يتحرك بسلاسة
/// مع نبضة الثانية، ونسبة مئوية ظاهرة بجانبه.
class SessionProgress extends ConsumerWidget {
  final Map<String, Object?> session;
  const SessionProgress({super.key, required this.session});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (session['type'] != SType.fixed) return const SizedBox.shrink();
    final now = ref.watch(tickProvider).valueOrNull ?? DateTime.now().millisecondsSinceEpoch;
    final f = sessionProgressFraction(session, now);
    final paused = session['status'] == 'paused';
    final c = f >= 1 ? C.red : (paused || f > .85 ? C.amber : C.cyan);
    final pct = (f * 100).round();
    return Semantics(
      label: 'انقضى $pct% من مدة الجلسة',
      child: Row(children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 8,
              color: Colors.white.withOpacity(.14),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.linear,
                  widthFactor: f,
                  heightFactor: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(6),
                      boxShadow: [BoxShadow(color: c.withOpacity(.55), blurRadius: 8)],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 44,
          child: Text('$pct%', style: T.num(14, color: c), textAlign: TextAlign.end),
        ),
      ]),
    );
  }
}
