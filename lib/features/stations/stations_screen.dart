import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/anim.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../../repos/partition_repo.dart';
import '../../repos/session_repo.dart';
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
                          maxCrossAxisExtent: 380, mainAxisExtent: 330, crossAxisSpacing: 20, mainAxisSpacing: 20),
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
/// partition_1 معتمدة ومضمّنة؛ الخانات 2/3/4 جاهزة — تظهر فور إضافة
/// ملفاتها إلى assets/images + pubspec، دون أي تغيير آخر في الكود.
/// يعيد null إن لم توجد صورة لهذا الترتيب.
String? partitionBgAsset(int index) {
  switch (index) {
    case 0:
      return 'assets/images/partition_1.png';
    case 1:
      return 'assets/images/partition_2.png';
    case 2:
      return 'assets/images/partition_3.png';
    case 3:
      return 'assets/images/partition_4.png';
    default:
      return null;
  }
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
        Expanded(child: s == null ? _idle(st) : _live(s)),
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
    final price = PartitionRepo.hourlyOf(partition);
    return Center(
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(st.icon, size: 44, color: st.color.withOpacity(.85)),
        const SizedBox(height: 10),
        if (st.key == 'available') ...[
          Text(egp(price), style: T.num(26, color: C.text)),
          Text('سعر الساعة', style: T.tiny),
        ] else
          Text(st.key == 'maintenance' ? 'خارج الخدمة للصيانة' : 'موقوف من الأدمن', style: T.small),
      ]),
    );
  }

  Widget _live(Map<String, Object?> s) {
    final type = s['type'] as String;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Center(child: LiveTimer(session: s, size: 46, countdown: type == SType.fixed)),
      if (type == SType.fixed) ...[
        const SizedBox(height: 8),
        Center(child: Text('الوقت المتبقي من ${fmtMinutes(toI(s['planned_minutes']))}', style: T.tiny)),
        const SizedBox(height: 8),
        SessionProgress(session: s),
      ],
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
