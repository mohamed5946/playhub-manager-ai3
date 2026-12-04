import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/user_role.dart';
import '../repositories/partition_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/user_repository.dart';
import 'password_service.dart';
import 'recovery_service.dart';

/// نتيجة الإعداد الأولي.
class SetupResult {
  const SetupResult({required this.success, this.ownerId, this.message, this.variableCode});

  final bool success;
  final int? ownerId;
  final String? message;

  /// الكود المتغيّر للاستعادة كما عُرض للمالك في الخطوة الأخيرة —
  /// بصمته فقط هي المخزّنة؛ النص نفسه لا يُحفظ في أي مكان.
  final String? variableCode;
}

/// الإعداد الأولي كله في معاملة واحدة.
///
/// إنشاء الباسورد والأجهزة والمالك وسعر الساعة يتم في `transaction` واحدة،
/// فلو اتقفل التطبيق في أثناء العملية لا تبقى بيانات ناقصة:
/// إما اكتمل الإعداد كله أو لم يُكتب شيء.
class SetupService {
  SetupService({
    required AppDatabase appDatabase,
    required UserRepository users,
    required PartitionRepository partitions,
    required SettingsRepository settings,
    required PasswordService passwordService,
    required RecoveryService recoveryService,
  })  : _appDatabase = appDatabase,
        _users = users,
        _partitions = partitions,
        _settings = settings,
        _passwordService = passwordService,
        _recoveryService = recoveryService;

  final AppDatabase _appDatabase;
  final UserRepository _users;
  final PartitionRepository _partitions;
  final SettingsRepository _settings;
  final PasswordService _passwordService;
  final RecoveryService _recoveryService;

  /// ينفّذ خطوات الإعداد كاملة داخل معاملة واحدة.
  ///
  /// [variableCode]: الكود المتغيّر كما عُرض للمالك في الشاشة — تُحفظ
  /// بصمته فقط. [mainRecoveryCode]: الكود الرئيسي الذي كتبه المالك
  /// (اختياري) — تُحفظ بصمته فقط.
  Future<SetupResult> run({
    required String adminPassword,
    required int partitionCount,
    required int baseHourlyRate,
    required String ownerUsername,
    required String ownerPassword,
    String? variableCode,
    String? mainRecoveryCode,
  }) async {
    // التشفير خارج المعاملة لأنه بطيء، والمعاملة تُقفل الجداول.
    final adminHash = await _passwordService.hash(adminPassword);
    final ownerHash = await _passwordService.hash(ownerPassword);
    final shownVariableCode =
        variableCode ?? RecoveryService.generateVariableCode();
    final variableHash = await _passwordService.hash(
      RecoveryService.normalizeCode(shownVariableCode),
    );
    final trimmedMain = mainRecoveryCode?.trim() ?? '';
    final mainHash = trimmedMain.isEmpty
        ? null
        : await _passwordService.hash(
            RecoveryService.normalizeCode(trimmedMain),
          );

    final ownerId =
        await _appDatabase.database.transaction((Transaction txn) async {
      await _users.saveAdminPassword(adminHash, executor: txn);

      final pricing = await _settings.loadPricing(executor: txn);
      await _settings.savePricing(
        pricing.copyWith(
          baseHourlyRate: baseHourlyRate,
          // مالتي يبدأ من سعر الساعة الحالي (D3) — بدونه يبقى 0 في التثبيت
          // الجديد وتُحسب جلسات المالتي بـ 0.
          multiHourlyRate: baseHourlyRate,
        ),
        executor: txn,
      );

      for (var index = 1; index <= partitionCount; index++) {
        await _partitions.create(
          name: 'Partition $index',
          deviceType: 'PS4',
          executor: txn,
        );
      }

      final id = await _users.createUser(
        username: ownerUsername,
        displayName: ownerUsername,
        role: UserRole.owner,
        passwordHash: ownerHash,
        mustChangePassword: false,
        executor: txn,
      );

      await _recoveryService.storeVariableCodeHash(
        variableHash,
        executor: txn,
      );
      if (mainHash != null) {
        await _recoveryService.storeMainCodeHash(mainHash, executor: txn);
      }

      await _settings.markSetupComplete(executor: txn);
      return id;
    });

    return SetupResult(
      success: true,
      ownerId: ownerId,
      variableCode: shownVariableCode,
    );
  }
}
