import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/settings.dart';
import '../../providers.dart';
import '../../repos/session_repo.dart';
import '../../repos/shift_repo.dart';

class AlertItem {
  final String id;
  final String title;
  final String detail;
  final Color color;
  final IconData icon;
  final int? sessionId;
  final bool urgentSound;
  const AlertItem(this.id, this.title, this.detail, this.color, this.icon, {this.sessionId, this.urgentSound = false});
}

final cashDiffCountProvider = FutureProvider<int>((ref) {
  ref.watch(revisionProvider);
  return ShiftRepo.unreviewedDiffCount();
});

/// التنبيهات التشغيلية والمالية (القسم 11.5)
final alertsProvider = Provider<List<AlertItem>>((ref) {
  final now = ref.watch(tickProvider).valueOrNull ?? DateTime.now().millisecondsSinceEpoch;
  final sessions = ref.watch(openSessionsProvider).valueOrNull ?? const [];
  final low = ref.watch(lowStockProvider).valueOrNull ?? const [];
  final parts = ref.watch(partitionsProvider).valueOrNull ?? const [];
  final diffs = ref.watch(cashDiffCountProvider).valueOrNull ?? 0;
  ref.watch(revisionProvider);

  final out = <AlertItem>[];
  final warn = Settings.getI('warn_minutes') * 60;
  final pname = {for (final p in parts) p['id'] as int: p['name'] as String};

  for (final s in sessions) {
    if (s['type'] == SType.fixed && s['status'] == 'active') {
      final left = toI(s['planned_minutes']) * 60 - SessionRepo.elapsedOf(s, now);
      final name = pname[toI(s['partition_id'])] ?? '';
      if (left <= 0) {
        out.add(AlertItem('exp-${s['id']}', 'انتهت مدة الجلسة', '$name — انتهى الوقت المحدد', C.red, Icons.timer_off_rounded,
            sessionId: toI(s['id']), urgentSound: true));
      } else if (left <= warn) {
        out.add(AlertItem('near-${s['id']}', 'اقتراب انتهاء الجلسة', '$name — متبقي ${fmtClock(left)}', C.amber, Icons.timer_rounded,
            sessionId: toI(s['id'])));
      }
    }
  }
  for (final p in low) {
    out.add(AlertItem('low-${p['id']}', 'انخفاض مخزون', '${p['name']} — المتبقي ${num2(toD(p['stock']))}', C.amber, Icons.inventory_2_rounded));
  }
  for (final p in parts) {
    if (p['status'] == 'maintenance') {
      out.add(AlertItem('mnt-${p['id']}', 'جهاز يحتاج صيانة', '${p['name']} في الصيانة', C.violet, Icons.build_rounded));
    }
  }
  if (diffs > 0) {
    out.add(AlertItem('diff', 'فرق في الخزنة', '$diffs وردية مُغلقة اليوم بها فرق', C.red, Icons.account_balance_wallet_rounded));
  }
  if (Settings.get('last_backup_ok') == '0') {
    out.add(const AlertItem('backup', 'فشل النسخ الاحتياطي', 'آخر نسخة لم تكتمل — افتح شاشة النسخ الاحتياطي', C.red, Icons.backup_rounded));
  }
  return out;
});
