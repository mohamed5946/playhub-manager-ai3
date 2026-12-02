import '../repositories/audit_repository.dart';
import 'diagnostics_service.dart';

/// سجل التدقيق — يفعلها ومتى وقبل/بعد.
class AuditService {
  AuditService({
    required this.repository,
    required this.diagnostics,
  });

  final AuditRepository repository;
  final DiagnosticsService diagnostics;

  /// تسجيل عملية إدارية أو حساسة.
  Future<void> record({
    required String action,
    required String actor,
    String? entityType,
    int? entityId,
    String? details,
  }) async {
    await repository.log(
      action: action,
      actor: actor,
      entityType: entityType,
      entityId: entityId,
      details: details,
    );
  }
}
