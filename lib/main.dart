import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app.dart';
import 'data/audit.dart';
import 'data/database.dart';
import 'data/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // سجل التشخيص الداخلي: أي خطأ غير متوقع يُسجَّل بسببه الدقيق دون بيانات حساسة
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    Diag.error('flutter', details.exceptionAsString());
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    Diag.error('platform', error.toString());
    return true;
  };

  await AppDb.open();
  await Settings.load();
  runApp(const ProviderScope(child: PlayHubApp()));
}
