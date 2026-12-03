import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../repositories/audit_repository.dart';
import 'diagnostics_service.dart';

/// الفاعل الحالي كما تراه حالة المصادقة — يُضبط مرة واحدة من
/// AppGate (أعلى الشجرة) عند كل تغيير في حالة الدخول، فيحلّ
/// AuditService الفاعل من نفسه دون أن يمرّر كل متصل اسمه بيده.
/// لا يعتمد على Riverpod هنا عمدًا: مزوّد التدقيق يُقرأ داخل
/// AuthController نفسه، فربطه بمزوّد المصادقة يصنع دورة اعتماد.
typedef AuditActorResolver = ({int id, String username})? Function();

/// سجل التدقيق — نقطة الاختناق الوحيدة للإسناد: يحلّ الفاعل
/// (المعرّف + لقطة الاسم) من نفسه لكل صف، ويربط قبل/بعد.
/// متصل يمرّر actor/actorUserId صراحةً يتقدّم على الحلّ التلقائي
/// (حالات الدخول، حيث المستخدم معروف محليًا قبل تحديث الحالة).
class AuditService {
  AuditService({
    required this.repository,
    required this.diagnostics,
  });

  final AuditRepository repository;
  final DiagnosticsService diagnostics;

  static AuditActorResolver? _actorResolver;

  static void setActorResolver(AuditActorResolver? resolver) {
    _actorResolver = resolver;
  }

  /// تسجيل عملية إدارية أو حساسة.
  Future<void> record({
    required String action,
    String? actor,
    int? actorUserId,
    String? entityType,
    int? entityId,
    String? details,
    Map<String, Object?>? beforeJson,
    Map<String, Object?>? afterJson,
    DatabaseExecutor? executor,
  }) async {
    final resolved = _actorResolver?.call();
    await repository.log(
      action: action,
      actor: actor ?? resolved?.username ?? '—',
      actorUserId: actorUserId ?? resolved?.id,
      entityType: entityType,
      entityId: entityId,
      details: details,
      beforeJson: beforeJson,
      afterJson: afterJson,
      executor: executor,
    );
  }

  /// تسجيل حدث نظامي — الفاعل "النظام" بلا معرّف مستخدم.
  Future<void> recordSystem({
    required String action,
    String? entityType,
    int? entityId,
    String? details,
    DatabaseExecutor? executor,
  }) async {
    await repository.log(
      action: action,
      actor: 'النظام',
      entityType: entityType,
      entityId: entityId,
      details: details,
      executor: executor,
    );
  }
}
