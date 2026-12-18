import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/session_repo.dart';
import '../../repos/shift_repo.dart';
import '../../services/recovery_service.dart';

/// نافذة التنبيهات (تُفتح من جرس الأعلى أو بالضغط على الـ toast).
Future<void> showNotificationsDialog(BuildContext context) async {
  await showGlassDialog<void>(
    context,
    builder: (c) => const _NotificationsDialog(),
  );
}

class _NotificationsDialog extends ConsumerWidget {
  const _NotificationsDialog();

  /// إقرار تحذير عجز الافتتاح (v1.3.6): للمالك فقط؛ بعد الإقرار يختفي
  /// التحذير نهائيًا ولا يظهر مجددًا.
  Future<void> _ack(BuildContext context, WidgetRef ref, int alertId) async {
    final user = ref.read(currentUserProvider);
    if (user == null || !Perm.isAdmin(user.role)) {
      toast(context, 'إقرار التحذير للمالك فقط', error: true);
      return;
    }
    await ShiftRepo.acknowledgeSafeAlert(alertId, user.id);
    bump(ref);
    if (context.mounted) toast(context, 'تم إقرار التحذير');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(alertsProvider);
    return DialogShell(
      title: 'التنبيهات',
      width: 520,
      child: alerts.isEmpty
          ? const EmptyState(icon: Icons.check_circle_rounded, title: 'كل شيء على ما يرام')
          : Column(children: [
              for (final a in alerts)
                GestureDetector(
                  onTap: a.ackSafeAlertId == null ? null : () => _ack(context, ref, a.ackSafeAlertId!),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: a.color.withOpacity(.1),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: a.color.withOpacity(.35)),
                    ),
                    child: Row(children: [
                      Icon(a.icon, color: a.color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(a.title, style: T.body.copyWith(fontWeight: FontWeight.w800)),
                          Text(a.detail, style: T.small),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ]),
      actions: [PHButton('إغلاق', kind: BtnKind.soft, onTap: () => Navigator.pop(context))],
    );
  }
}

class AlertItem {
  final String id;
  final String title;
  final String detail;
  final Color color;
  final IconData icon;
  final int? sessionId;
  final bool urgentSound;

  /// v1.3.6 — رقم تحذير عجز الافتتاح (إن كان هذا التنبيه واحدًا منها):
  /// الضغط عليه يُقرّه فيختفي نهائيًا.
  final int? ackSafeAlertId;
  const AlertItem(this.id, this.title, this.detail, this.color, this.icon,
      {this.sessionId, this.urgentSound = false, this.ackSafeAlertId});
}

final cashDiffCountProvider = FutureProvider<int>((ref) {
  ref.watch(revisionProvider);
  return ShiftRepo.unreviewedDiffCount();
});

/// تحذيرات عجز الافتتاح غير المُقَرّة (v1.3.6) — تبقى ظاهرة حتى يُقرّها المالك.
final safeAlertsProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  return ShiftRepo.pendingSafeAlerts();
});

/// عدد أكواد استعادة كلمة مرور المالك الصالحة بكل أنواعها (v1.3.7).
final recoveryCodeCountProvider = FutureProvider<int>((ref) {
  ref.watch(revisionProvider);
  return RecoveryService.activeRecoveryCodeCount();
});

/// التنبيهات التشغيلية والمالية (القسم 11.5)
final alertsProvider = Provider<List<AlertItem>>((ref) {
  final now = ref.watch(tickProvider).valueOrNull ?? DateTime.now().millisecondsSinceEpoch;
  final sessions = ref.watch(openSessionsProvider).valueOrNull ?? const [];
  final low = ref.watch(lowStockProvider).valueOrNull ?? const [];
  final parts = ref.watch(partitionsProvider).valueOrNull ?? const [];
  final diffs = ref.watch(cashDiffCountProvider).valueOrNull ?? 0;
  final safeAlerts = ref.watch(safeAlertsProvider).valueOrNull ?? const [];
  final recoveryCodes = ref.watch(recoveryCodeCountProvider).valueOrNull;
  final currentUser = ref.watch(currentUserProvider);
  ref.watch(revisionProvider);

  final out = <AlertItem>[];
  final warn = Settings.getI('warn_minutes') * 60;
  final pname = {for (final p in parts) p['id'] as int: p['name'] as String};

  for (final s in sessions) {
    if (s['type'] == SType.fixed && s['status'] == 'active') {
      final left = toI(s['planned_minutes']) * 60 - SessionRepo.elapsedOf(s, now);
      final name = pname[toI(s['partition_id'])] ?? '';
      if (left <= 0) {
        out.add(AlertItem('exp-${s['id']}', 'انتهت مدة الجلسة', '$name — انتهى الوقت المحدد', C.danger, Icons.timer_off_rounded,
            sessionId: toI(s['id']), urgentSound: true));
      } else if (left <= warn) {
        out.add(AlertItem('near-${s['id']}', 'اقتراب انتهاء الجلسة', '$name — متبقي ${fmtClock(left)}', C.warning, Icons.timer_rounded,
            sessionId: toI(s['id'])));
      }
    }
  }
  for (final p in low) {
    out.add(AlertItem('low-${p['id']}', 'انخفاض مخزون', '${p['name']} — المتبقي ${num2(toD(p['stock']))}', C.warning, Icons.inventory_2_rounded));
  }
  for (final p in parts) {
    if (p['status'] == 'maintenance') {
      out.add(AlertItem('mnt-${p['id']}', 'جهاز يحتاج صيانة', '${p['name']} في الصيانة', C.warning, Icons.build_rounded));
    }
  }
  if (diffs > 0) {
    out.add(AlertItem('diff', 'فرق في الخزنة', '$diffs وردية مُغلقة اليوم بها فرق', C.danger, Icons.account_balance_wallet_rounded));
  }
  // v1.3.6 — عجز افتتاح الوردية: يبقى ظاهرًا حتى يُقرّه المالك بالضغط عليه.
  for (final a in safeAlerts) {
    out.add(AlertItem(
      'safe-short-${a['id']}',
      'عجز في افتتاح الوردية',
      'المتوقع ${egp(toD(a['expected']))} — المعدود ${egp(toD(a['counted']))} — العجز ${egp(toD(a['shortfall']))}. اضغط للإقرار (المالك فقط).',
      C.danger,
      Icons.warning_rounded,
      ackSafeAlertId: toI(a['id']),
    ));
  }
  // v1.3.7 (بند 4): لا أكواد استعادة صالحة — للمالك فقط، فلا يعرف
  // الموظفون أن باب الاستعادة مغلق. يختفي فور إنشاء كود من الأمان.
  if (recoveryCodes == 0 && currentUser != null && Perm.isAdmin(currentUser.role)) {
    out.add(const AlertItem(
      'recovery-codes-zero',
      'لا توجد أكواد استعادة صالحة',
      'لو نسيت كلمة مرور المالك لن تستطيع استعادتها من البرنامج — أنشئ كودًا من الإعدادات ← الأمان والتدقيق.',
      C.red,
      Icons.key_off_rounded,
    ));
  }
  if (Settings.get('last_backup_ok') == '0') {
    out.add(const AlertItem('backup', 'فشل النسخ الاحتياطي', 'آخر نسخة لم تكتمل — افتح شاشة النسخ الاحتياطي', C.danger, Icons.backup_rounded));
  }
  return out;
});
