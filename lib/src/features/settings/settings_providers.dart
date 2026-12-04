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

/// التبويب المفتوح داخل الإعدادات — يتيح للقايمة الجانبية
/// فتح تبويب محدد (مثل التحديثات) مباشرة.
final settingsTabProvider = StateProvider<int>((Ref ref) => 0);

/// إعدادات المحل المحفوظة.
final appSettingsProvider = FutureProvider<AppSettings>(
  (Ref ref) => ref.watch(settingsRepositoryProvider).loadAppSettings(),
);

/// وضع المطور — يتحكم في ظهور السجل التشخيصي وسجل التدقيق في السجلات.
/// افتراضيًا مغلق (المفتاح غير موجود = مغلق).
final developerModeProvider = FutureProvider<bool>(
  (Ref ref) async =>
      (await ref.watch(settingsRepositoryProvider).read('developer_mode')) ==
      '1',
);
