import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'data/audit.dart';
import 'data/settings.dart';
import 'repos/customer_repo.dart';
import 'repos/maintenance_repo.dart';
import 'repos/partition_repo.dart';
import 'repos/product_repo.dart';
import 'repos/session_repo.dart';
import 'repos/shift_repo.dart';
import 'services/auth_service.dart';

/// هل اكتمل الإعداد الأول؟ (حذف قاعدة البيانات يرجّعه false)
final setupDoneProvider = StateProvider<bool>((ref) => Settings.setupDone);

/// المستخدم الحالي (null = غير مسجّل)
final currentUserProvider = StateProvider<AuthUser?>((ref) => null);

/// إعدادات الأدمن مفتوحة؟ (تُقفل تلقائيًا)
final settingsUnlockedProvider = StateProvider<bool>((ref) => false);

/// تبويب الإعدادات المطلوب فتحه عند الدخول التالي (v1.3.7) — زر
/// «سجّل الدراعات» يضبطه على 'partitions' فيفتح إعداد الأجهزة
/// والدراعات مباشرة بدل أول تبويب. شاشة الإعدادات تستهلكه وتصفّره.
final settingsTabProvider = StateProvider<String>((ref) => 'products');

/// رقم يزداد بعد كل تعديل على البيانات ليُعاد تحميل القوائم
final revisionProvider = StateProvider<int>((ref) => 0);

void bump(WidgetRef ref) => ref.read(revisionProvider.notifier).state++;
void bumpRef(Ref ref) => ref.read(revisionProvider.notifier).state++;

/// نبضة كل ثانية — كل عدّاد يشترك بها وحده فلا تُعاد رسم الواجهة كلها
final tickProvider = StreamProvider<int>((ref) async* {
  yield DateTime.now().millisecondsSinceEpoch;
  yield* Stream.periodic(const Duration(seconds: 1), (_) => DateTime.now().millisecondsSinceEpoch);
});

final partitionsProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  return PartitionRepo.all();
});

final openSessionsProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  return SessionRepo.openSessions();
});

final productsProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  return ProductRepo.all();
});

final lowStockProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  return ProductRepo.lowStock();
});

final customersProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  return CustomerRepo.all();
});

/// أيدي التحكم بترقيمها ووحداتها وحالتها (v1.3.1: مستطيلات الدراعات في بطاقة الجلسة).
final controllersProvider = FutureProvider<List<Map<String, Object?>>>((ref) {
  ref.watch(revisionProvider);
  return MaintenanceRepo.controllers();
});

final myShiftProvider = FutureProvider<Map<String, Object?>?>((ref) {
  ref.watch(revisionProvider);
  final u = ref.watch(currentUserProvider);
  if (u == null) return null;
  return ShiftRepo.openShiftFor(u.id);
});

/// تسجيل اسم المستخدم لسجل التدقيق عند تغيّره
final auditUserSyncProvider = Provider<void>((ref) {
  final u = ref.watch(currentUserProvider);
  Audit.currentUser = u?.username ?? 'system';
});
