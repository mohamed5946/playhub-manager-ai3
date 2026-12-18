import 'dart:io' show Platform;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import 'app.dart';
import 'core/theme.dart' show kAppTitle;
import 'data/audit.dart';
import 'data/database.dart';
import 'data/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // v1.3.6 — نافذة Windows Hello قد تُفقد البرنامج تفعيل نافذته فيتوقف
  // الكيبورد عن الكتابة؛ التهيئة هنا تتيح إعادة التفعيل بعد البصمة.
  // أي فشل هنا لا يوقف التشغيل أبدًا.
  if (Platform.isWindows) {
    try {
      await windowManager.ensureInitialized();
      // عنوان النافذة باسم البرنامج لا باسم الملف التنفيذي (v1.3.7) —
      // لا يوجد windows runner في هذا الفرع، فالعنوان يُضبط من هنا.
      await windowManager.setTitle(kAppTitle);
    } catch (_) {}
  }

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
