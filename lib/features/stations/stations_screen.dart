import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/maintenance_repo.dart';
import '../../repos/session_repo.dart';
import 'controller_dialogs.dart';
import 'live.dart';
import 'session_dialogs.dart';

/// شاشة الأجهزة: شبكة بطاقات بعدد الـ Partitions المعرّفة في الإعدادات (القسم 7.1)
class StationsScreen extends ConsumerWidget {
  const StationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = ref.watch(partitionsProvider);
    final sessions = ref.watch(openSessionsProvider).valueOrNull ?? const [];
    final byPart = {for (final s in sessions) toI(s['partition_id']): s};

    return ScreenPad(
      child: parts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(icon: Icons.error_rounded, title: 'تعذر تحميل الأجهزة', hint: '$e'),
        data: (list) {
          final states = [for (final p in list) PartitionState.of(p, byPart[p['id'] as int])];
          int count(String k) => states.where((s) => s.key == k).length;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PageHeader('الأجهزة', subtitle: '${list.length} ${list.length == 1 ? 'غرفة' : 'غرف'} — كل غرفة بها جهاز واحد', actions: [
              _Count('متاح', count('available'), C.green),
              _Count('يعمل', count('running') + count('paused'), C.cyan),
              _Count('بانتظار الدفع', count('awaiting'), C.violet),
            ]),
            Expanded(
              child: list.isEmpty
                  ? const EmptyState(icon: Icons.sports_esports_rounded, title: 'لا توجد أجهزة', hint: 'يضيفها الأدمن من الإعدادات ← الأجهزة / الـ Partitions')
                  : GridView.builder(
                      padding: const EdgeInsets.only(bottom: 20),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 380, mainAxisExtent: 400, crossAxisSpacing: 20, mainAxisSpacing: 20),
                      itemCount: list.length,
                      itemBuilder: (_, i) => Staggered(index: i, child: StationCard(partition: list[i], session: byPart[list[i]['id'] as int], bgIndex: i)),
                    ),
            ),
          ]);
        },
      ),
    );
  }
}

class _Count extends StatelessWidget {
  final String label;
  final int n;
  final Color color;
  const _Count(this.label, this.n, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(.3)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('$n', style: T.num(22, color: color)),
          const SizedBox(width: 10),
          Text(label, style: T.small.copyWith(color: color)),
        ]),
      );
}

/// مسار صورة خلفية بطاقة الجهاز حسب ترتيبها في الشبكة (0-based).
/// v1.3.1: صورة الدراع المعتمدة (partition_1) على كل البطاقات الأربع —
/// صور البرتيشن 2/3/4 الخاصة لم تُعتمد بعد، فلا تُضمَّن.
String? partitionBgAsset(int index) {
  if (index >= 0 && index <= 3) return 'assets/images/partition_1.png';
  return null;
}

class StationCard extends ConsumerWidget {
  final Map<String, Object?> partition;
  final Map<String, Object?>? session;
  final bool compact;
  final int bgIndex;
  const StationCard({super.key, required this.partition, required this.session, this.compact = false, this.bgIndex = -1});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = PartitionState.of(partition, session);
    final s = session;
    final isVip = partition['room_class'] == 'vip';
    final bg = partitionBgAsset(bgIndex);
    // أيدي تحكم الجلسة: المسجّلة عليها، وإلا المعيّنة للوحدة (v1.3.1).
    final allCtrls = ref.watch(controllersProvider).valueOrNull ?? const [];
    final sessionCtrls = s == null ? const <Map<String, Object?>>[] : MaintenanceRepo.sessionControllers(s, partition['id'] as int, allCtrls);

    final card = Glass(
      glow: st.key == 'available' ? null : st.color,
      tint: st.key == 'running' ? C.cyan : null,
      padding: const EdgeInsets.all(20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text('${partition['name']}', style: T.h2, maxLines: 1, overflow: TextOverflow.ellipsis)),
                if (isVip) ...[const SizedBox(width: 8), const Icon(Icons.workspace_premium_rounded, color: C.amber, size: 20)],
              ]),
              const SizedBox(height: 2),
              Text(
                '${partition['device_type']}${partition['device_model'] != null && '${partition['device_model']}'.isNotEmpty ? ' · ${partition['device_model']}' : ''}',
                style: T.small,
              ),
            ]),
          ),
          StatusPill(st.label, st.color, icon: st.icon),
        ]),
        const SizedBox(height: 18),
        Expanded(child: s == null ? _idle(st) : _live(s, sessionCtrls)),
        const SizedBox(height: 14),
        _actions(context, ref, st),
      ]),
    );
    if (bg == null) return card;
    // خلفية صورة مع طبقة تعتيم — تظهر فقط إن حُمّلت الصورة فعلًا؛
    // إن لم توجد الصورة (خانة غير معتمدة بعد) تبقى البطاقة الزجاجية العادية.
    return ClipRRect(
      borderRadius: BorderRadius.circular(R.l),
      child: Stack(children: [
        Positioned.fill(
          child: Image.asset(
            bg,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              if (frame == null) return const SizedBox.shrink();
              return Stack(children: [
                Positioned.fill(child: child),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black.withOpacity(.42), Colors.black.withOpacity(.72)],
                      ),
                    ),
                  ),
                ),
              ]);
            },
          ),
        ),
        card,
      ]),
    );
  }

  Widget _idle(PartitionState st) {
    // v1.3.1: لا أيقونة ولا سعر في منتصف البطاقة — يبقى الفراغ لتظهر خلفية
    // الدراع، وتظهر الأسعار في نافذة بدء الجلسة فقط.
    if (st.key == 'available') return const SizedBox.shrink();
    return Center(
      child: Text(st.key == 'maintenance' ? 'خارج الخدمة للصيانة' : 'موقوف من الأدمن', style: T.small),
    );
  }

  Widget _live(Map<String, Object?> s, List<Map<String, Object?>> ctrls) {
    final type = s['type'] as String;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Center(child: LiveTimer(session: s, size: 46, countdown: type == SType.fixed)),
      if (type == SType.fixed) ...[
        const SizedBox(height: 8),
        Center(child: Text('الوقت المتبقي من ${fmtMinutes(toI(s['planned_minutes']))}', style: T.tiny)),
        const SizedBox(height: 8),
        SessionProgress(session: s),
      ],
      const SizedBox(height: 10),
      _controllersRow(ctrls, s),
      const Spacer(),
      Row(children: [
        Expanded(child: Text(SType.label(type), style: T.small)),
        if (toI(s['players']) >= 3) ...[const StatusPill('Multi', C.violet), const SizedBox(width: 10)],
        LiveAmount(session: s, size: 22),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        Icon(Icons.person_rounded, size: 15, color: C.text3),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${s['customer_name'] ?? 'بدون عميل'} · ${s['players']} ${toI(s['players']) == 1 ? 'لاعب' : 'لاعبين'} · ${s['staff'] ?? ''}',
            style: T.tiny,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ]),
    ]);
  }

  /// مستطيلا يدي تحكم الجلسة جنبًا إلى جنب (v1.3.1) — الضغط على أيٍّ منهما
  /// يفتح نافذة تفاصيل يد التحكم والاستبدال.
  Widget _controllersRow(List<Map<String, Object?>> ctrls, Map<String, Object?> s) {
    if (ctrls.isEmpty) {
      return Container(
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withOpacity(.1)),
        ),
        child: Text('لم يتم تعيين أيدي تحكم لهذه الوحدة — عيّنها من الإعدادات', style: T.tiny, textAlign: TextAlign.center),
      );
    }
    final shown = ctrls.take(2).toList();
    return SizedBox(
      height: 72,
      child: Row(children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _controllerTile(shown[i], s)),
        ],
        // إن كانت يد واحدة فقط معيّنة، يبقى مكان الثانية فارغًا بنفس الحجم.
        if (shown.length == 1)
          const Expanded(
              child: SizedBox.shrink()),
      ]),
    );
  }

  Widget _controllerTile(Map<String, Object?> c, Map<String, Object?> s) {
    final faulty = c['status'] != 'ok';
    return Consumer(builder: (context, ref, _) {
      return Pressable(
        onTap: () => showControllerDetails(context, ref, c, s),
        builder: (_, hover) => AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(hover ? .12 : .07),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: faulty ? C.red.withOpacity(.55) : Colors.white.withOpacity(.12)),
          ),
          child: Row(children: [
            Icon(Icons.sports_esports_rounded, size: 22, color: faulty ? C.red : C.cyan),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('يد التحكم', style: T.tiny.copyWith(color: C.text2)),
                const SizedBox(height: 2),
                Row(children: [
                  Text('${c['code']}', style: T.num(22, color: C.text)),
                  const Spacer(),
                  Text(faulty ? 'تحتاج صيانة' : 'سليمة',
                      style: T.tiny.copyWith(color: faulty ? C.red : C.green)),
                ]),
              ]),
            ),
          ]),
        ),
      );
    });
  }

  Widget _actions(BuildContext context, WidgetRef ref, PartitionState st) {
    final s = session;
    switch (st.key) {
      case 'available':
        return PHButton('ابدأ جلسة', icon: Icons.play_arrow_rounded, kind: BtnKind.success, expand: true, onTap: () => showStartSession(context, ref, partition));
      case 'running':
        return Row(children: [
          IconBtn(Icons.pause_rounded, tooltip: 'إيقاف مؤقت', onTap: () async {
            await SessionRepo.pause(s!['id'] as int);
            bump(ref);
          }),
          const SizedBox(width: 8),
          IconBtn(Icons.local_cafe_rounded, tooltip: 'إضافة منتج', onTap: () => showAddItems(context, ref, s!['id'] as int)),
          if (s!['type'] == SType.fixed) ...[
            const SizedBox(width: 8),
            IconBtn(Icons.more_time_rounded, tooltip: 'تمديد', onTap: () => showExtend(context, ref, s['id'] as int)),
          ],
          const SizedBox(width: 10),
          Expanded(child: PHButton('إنهاء', icon: Icons.stop_rounded, kind: BtnKind.danger, expand: true, onTap: () => endSessionFlow(context, ref, s))),
        ]);
      case 'paused':
        return Row(children: [
          Expanded(
            child: PHButton('استئناف', icon: Icons.play_arrow_rounded, expand: true, onTap: () async {
              await SessionRepo.resume(s!['id'] as int);
              bump(ref);
            }),
          ),
          const SizedBox(width: 10),
          IconBtn(Icons.stop_rounded, color: C.red, tooltip: 'إنهاء', onTap: () => endSessionFlow(context, ref, s!)),
        ]);
      case 'awaiting':
        return Row(children: [
          IconBtn(Icons.local_cafe_rounded, tooltip: 'إضافة منتج', onTap: () => showAddItems(context, ref, s!['id'] as int)),
          const SizedBox(width: 10),
          Expanded(child: PHButton('الدفع وإصدار الفاتورة', icon: Icons.receipt_long_rounded, kind: BtnKind.primary, expand: true, onTap: () => showCheckout(context, ref, s!['id'] as int))),
        ]);
      default:
        return const SizedBox(height: 46);
    }
  }
}
