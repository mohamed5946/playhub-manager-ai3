import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/pricing_config.dart';
import '../../providers.dart';

/// قواعد التسعير العامة — يحددها الأدمن ويؤثر على الجلسات الجديدة فقط.
final pricingConfigProvider = FutureProvider<PricingConfig>(
  (Ref ref) => ref.watch(settingsRepositoryProvider).loadPricing(),
);

/// مدة القفل التلقائي للإعدادات بعد الخمول — بالدقائق.
final settingsIdleTimeoutProvider = FutureProvider<int>(
  (Ref ref) async {
    final value = await ref.read(settingsRepositoryProvider).read(
          'settings_idle_timeout_minutes',
        );
    return int.tryParse(value) ?? 5;
  },
);
