import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/db/app_database.dart';
import 'data/models/order_item.dart';
import 'data/models/product.dart';
import 'data/repositories/audit_repository.dart';
import 'data/repositories/customer_repository.dart';
import 'data/repositories/invoice_repository.dart';
import 'data/repositories/order_repository.dart';
import 'data/repositories/partition_repository.dart';
import 'data/repositories/product_repository.dart';
import 'data/repositories/session_repository.dart';
import 'data/repositories/settings_repository.dart';
import 'data/repositories/tournament_repository.dart';
import 'data/repositories/user_repository.dart';
import 'data/services/audit_service.dart';
import 'data/services/backup_service.dart';
import 'data/services/diagnostics_service.dart';
import 'data/services/loyalty_service.dart';
import 'data/services/password_service.dart';
import 'data/services/pricing_service.dart';
import 'data/services/recovery_service.dart';
import 'data/services/setup_service.dart';

/// قاعدة البيانات المحلية — تُحقن من main قبل تشغيل التطبيق.
final appDatabaseProvider = Provider<AppDatabase>(
  (Ref ref) => throw UnimplementedError('قاعدة البيانات غير مهيأة'),
);

final diagnosticsServiceProvider = Provider<DiagnosticsService>(
  (Ref ref) => DiagnosticsService(),
);

final passwordServiceProvider = Provider<PasswordService>(
  (Ref ref) => PasswordService(),
);

final pricingServiceProvider = Provider<PricingService>(
  (Ref ref) => const PricingService(),
);

final loyaltyServiceProvider = Provider<LoyaltyService>(
  (Ref ref) => const LoyaltyService(),
);

final customerRepositoryProvider = Provider<CustomerRepository>(
  (Ref ref) => CustomerRepository(ref.watch(appDatabaseProvider)),
);

final userRepositoryProvider = Provider<UserRepository>(
  (Ref ref) => UserRepository(ref.watch(appDatabaseProvider)),
);

final partitionRepositoryProvider = Provider<PartitionRepository>(
  (Ref ref) => PartitionRepository(ref.watch(appDatabaseProvider)),
);

final productRepositoryProvider = Provider<ProductRepository>(
  (Ref ref) => ProductRepository(ref.watch(appDatabaseProvider)),
);

final sessionRepositoryProvider = Provider<SessionRepository>(
  (Ref ref) => SessionRepository(
    appDatabase: ref.watch(appDatabaseProvider),
    pricing: ref.watch(pricingServiceProvider),
  ),
);

final orderRepositoryProvider = Provider<OrderRepository>(
  (Ref ref) => OrderRepository(ref.watch(appDatabaseProvider)),
);

final invoiceRepositoryProvider = Provider<InvoiceRepository>(
  (Ref ref) => InvoiceRepository(ref.watch(appDatabaseProvider)),
);

final tournamentRepositoryProvider = Provider<TournamentRepository>(
  (Ref ref) => TournamentRepository(ref.watch(appDatabaseProvider)),
);

final auditRepositoryProvider = Provider<AuditRepository>(
  (Ref ref) => AuditRepository(ref.watch(appDatabaseProvider)),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (Ref ref) => SettingsRepository(ref.watch(appDatabaseProvider)),
);

final auditServiceProvider = Provider<AuditService>(
  (Ref ref) => AuditService(
    repository: ref.watch(auditRepositoryProvider),
    diagnostics: ref.watch(diagnosticsServiceProvider),
  ),
);

final setupServiceProvider = Provider<SetupService>(
  (Ref ref) => SetupService(
    appDatabase: ref.watch(appDatabaseProvider),
    users: ref.watch(userRepositoryProvider),
    partitions: ref.watch(partitionRepositoryProvider),
    settings: ref.watch(settingsRepositoryProvider),
    passwordService: ref.watch(passwordServiceProvider),
    recoveryService: ref.watch(recoveryServiceProvider),
  ),
);

/// أكواد الاستعادة وبوابة أدوات المطور — بصمات Argon2id فقط في قاعدة
/// البيانات، بلا نصوص صريحة.
final recoveryServiceProvider = Provider<RecoveryService>(
  (Ref ref) => RecoveryService(
    appDatabase: ref.watch(appDatabaseProvider),
    passwordService: ref.watch(passwordServiceProvider),
    audit: ref.watch(auditServiceProvider),
    diagnostics: ref.watch(diagnosticsServiceProvider),
  ),
);

final backupServiceProvider = Provider<BackupService>(
  (Ref ref) => BackupService(
    appDatabase: ref.watch(appDatabaseProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
    audit: ref.watch(auditServiceProvider),
    diagnostics: ref.watch(diagnosticsServiceProvider),
  ),
);

/// أصناف المنيو المفعّلة للبيع.
final menuItemsProvider = FutureProvider<List<Product>>(
  (Ref ref) => ref.watch(productRepositoryProvider).listActive(),
);

/// السطور النشطة (غير المحذوفة) لجلسة — تُحدَّث بـ ref.invalidate.
final orderItemsProvider = FutureProvider.family<List<OrderItem>, int>(
  (Ref ref, int sessionId) =>
      ref.watch(orderRepositoryProvider).listActiveForSession(sessionId),
);
