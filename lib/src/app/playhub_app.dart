import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/app_constants.dart';
import '../core/app_theme.dart';
import 'app_gate.dart';

/// جذر التطبيق — عربية بالكامل باتجاه RTL.
///
/// الأرقام إنجليزية (0-9) في كل مكان: تنسيق الفلوس `en_US`، والمؤقتات
/// والتواريخ `toString`، و`Intl.defaultLocale` في main مضبوط على
/// `ar-u-nu-latn` كشبكة أمان لأي تنسيق intl بلا لغة صريحة. لا يوجد
/// DateFormat أو منتقي تاريخ/وقت في التطبيق.
class PlayHubApp extends StatelessWidget {
  const PlayHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(),
      locale: const Locale('ar', 'EG'),
      supportedLocales: const <Locale>[Locale('ar', 'EG')],
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AppGate(),
    );
  }
}
