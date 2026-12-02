import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'src/app/playhub_app.dart';
import 'src/core/app_constants.dart';
import 'src/data/db/app_database.dart';
import 'src/data/models/diagnostics_entry.dart';
import 'src/data/repositories/session_repository.dart';
import 'src/data/services/diagnostics_service.dart';
import 'src/data/services/pricing_service.dart';
import 'src/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // قاعدة الأرقام: كل الأرقام في البرنامج بأرقام إنجليزية (0-9) فقط،
  // ولو ظهر رقم عربي شرقي فهو خطأ يتصلح. النص عربي عادي.
  // `ar-u-nu-latn` = عربي بنظام ترقيم لاتيني: أي تنسيق intl بلا لغة
  // صريحة يستخدم الأرقام الغربية. (تنسيق الفلوس أصلًا en_US.)
  Intl.defaultLocale = 'ar-u-nu-latn';

  final diagnostics = DiagnosticsService();

  try {
    final supportDirectory = await getApplicationSupportDirectory();
    final databasePath = p.join(
      supportDirectory.path,
      AppConstants.databaseFileName,
    );
    final database = await AppDatabase.open(
      filePath: databasePath,
      diagnostics: diagnostics,
    );

    // استرجاع الجلسات النشطة بعد إعادة تشغيل البرنامج بنفس المبالغ.
    final sessions = SessionRepository(
      appDatabase: database,
      pricing: const PricingService(),
    );
    await sessions.syncLiveAmounts();

    runApp(
      ProviderScope(
        overrides: <Override>[
          appDatabaseProvider.overrideWithValue(database),
        ],
        child: const PlayHubApp(),
      ),
    );
  } catch (error) {
    await diagnostics.log(
      level: DiagnosticsLevel.error,
      category: 'startup',
      message: 'تعذّر تشغيل البرنامج',
      details: error.toString(),
    );
    runApp(StartupFailureApp(error: error.toString()));
  }
}

/// شاشة فشل التشغيل — تشرح السبب بدل شاشة بيضاء.
class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({super.key, required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF000000),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.error_outline,
                  size: 44,
                  color: Color(0xFFFF453A),
                ),
                const SizedBox(height: 16),
                const Text(
                  'تعذّر تشغيل البرنامج',
                  style: TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0x99EBEBF5),
                    fontSize: 12.5,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
