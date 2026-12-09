import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/session_repo.dart';
import '../stations/live.dart';
import '../stations/session_dialogs.dart' show PartitionState;

/// شاشة العميل: اسم الجهاز ومدة الجلسة والوقت المتبقي والمبلغ الحالي — دون أي تحكم في PS4 (القسم 11.5)
class CustomerDisplayScreen extends ConsumerWidget {
  const CustomerDisplayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ScreenPad(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageHeader('شاشة العميل', subtitle: 'تُعرض على شاشة إضافية أو منفصلة للعملاء', actions: [
          PHButton('ملء الشاشة', icon: Icons.fullscreen_rounded, onTap: () => Navigator.of(context, rootNavigator: true).push(fadeRoute(const CustomerDisplayFull()))),
        ]),
        const Expanded(child: _Board()),
      ]),
    );
  }
}

class CustomerDisplayFull extends StatelessWidget {
  const CustomerDisplayFull({super.key});
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: AuroraBackground(
            child: Padding(
              padding: const EdgeInsets.all(40),
              child: Column(children: [
                Row(children: [
                  Text(Settings.get('shop_name'), style: T.display),
                  const Spacer(),
                  IconBtn(Icons.close_rounded, tooltip: 'إغلاق', onTap: () => Navigator.pop(context)),
                ]),
                const SizedBox(height: 24),
                const Expanded(child: _Board()),
              ]),
            ),
          ),
        ),
      );
}

class _Board extends ConsumerWidget {
  const _Board();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = ref.watch(partitionsProvider).valueOrNull ?? const [];
    final sessions = ref.watch(openSessionsProvider).valueOrNull ?? const [];
    final byPart = {for (final s in sessions) toI(s['partition_id']): s};
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 420, mainAxisExtent: 250, crossAxisSpacing: 22, mainAxisSpacing: 22),
      itemCount: parts.length,
      itemBuilder: (_, i) {
        final p = parts[i];
        final s = byPart[p['id'] as int];
        final st = PartitionState.of(p, s);
        final fixed = s != null && s['type'] == SType.fixed;
        return Staggered(
          index: i,
          child: Glass(
            glow: st.key == 'available' ? null : st.color,
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Expanded(child: Text('${p['name']}', style: T.h1)), StatusPill(st.label, st.color, icon: st.icon)]),
              const Spacer(),
              if (s == null)
                Center(child: Text(st.key == 'available' ? 'متاح الآن' : st.label, style: T.h2.copyWith(color: st.color)))
              else ...[
                Center(child: LiveTimer(session: s, size: 52, countdown: fixed)),
                Center(child: Text(fixed ? 'الوقت المتبقي' : 'مدة اللعب', style: T.small)),
                if (fixed) ...[const SizedBox(height: 10), SessionProgress(session: s)],
                const SizedBox(height: 12),
                Row(children: [Text('المبلغ الحالي', style: T.bodyDim), const Spacer(), LiveAmount(session: s, size: 26)]),
                if (fixed) _EndNotice(session: s),
              ],
              const Spacer(),
            ]),
          ),
        );
      },
    );
  }
}

class _EndNotice extends ConsumerWidget {
  final Map<String, Object?> session;
  const _EndNotice({required this.session});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(tickProvider).valueOrNull ?? DateTime.now().millisecondsSinceEpoch;
    final left = toI(session['planned_minutes']) * 60 - SessionRepo.elapsedOf(session, now);
    if (left > 300) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Pulse(child: Text(left <= 0 ? 'انتهى وقت الجلسة' : 'تنبيه: الوقت على وشك الانتهاء', style: T.body.copyWith(color: left <= 0 ? C.red : C.amber, fontWeight: FontWeight.w800))),
    );
  }
}
