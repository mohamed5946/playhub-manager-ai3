import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/app_settings.dart';
import '../../data/models/partition.dart';
import '../../data/models/user.dart';
import '../../providers.dart';

/// قائمة الـ Partitions كما يراها الأدمن.
final partitionListProvider = FutureProvider<List<Partition>>(
  (Ref ref) => ref.watch(partitionRepositoryProvider).listAll(),
);

/// قائمة حسابات الموظفين.
final userListProvider = FutureProvider<List<User>>(
  (Ref ref) => ref.watch(userRepositoryProvider).listUsers(),
);

/// إعدادات المحل المحفوظة.
final appSettingsProvider = FutureProvider<AppSettings>(
  (Ref ref) => ref.watch(settingsRepositoryProvider).loadAppSettings(),
);
