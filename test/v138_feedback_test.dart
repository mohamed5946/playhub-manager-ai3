import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/anim.dart';
import 'package:playhub_manager/core/widgets.dart';
import 'package:playhub_manager/features/shell/app_shell.dart';
import 'package:playhub_manager/services/backup_service.dart';

void main() {
  test('صفحة قاعدة البيانات اتشالت خالص من التنقل', () {
    final ids = [for (final g in kNav) for (final n in g.$2) n.id];
    expect(ids, isNot(contains('database')));
  });

  testWidgets('جدول 200 صف لا يبني 200 أنيميشن دخول', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: PHTable(
            headers: const ['أ', 'ب'],
            rows: [
              for (var i = 0; i < 200; i++)
                [Text('صف $i'), const Text('قيمة')],
            ],
          ),
        ),
      ),
    ));
    expect(find.byType(Staggered), findsNWidgets(12));
    expect(find.text('صف 199'), findsOneWidget);
  });

  test('حذف نسخة احتياطية يرفض أي ملف بره مجلد النسخ أو غير نسخة',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final tmp = await Directory.systemTemp.createTemp('ph_backup_del');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmp.path,
    );
    addTearDown(() => tmp.delete(recursive: true));
    final other = File('${tmp.path}/playhub_20260101_000000.db');
    await other.writeAsString('x');
    // بره مجلد النسخ المضبوط → رفض والملف يفضل موجود.
    expect(await BackupService.deleteOne(other.path), isFalse);
    expect(await other.exists(), isTrue);
    expect(await BackupService.deleteOne('${tmp.path}/notes.txt'), isFalse);
  });
}

// دفع جلسة بساعات الباقة جزئيًا (19 ديسمبر 2026) في ملف منفصل:
// test/v138_package_payment_test.dart
