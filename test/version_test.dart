import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/services/update_service.dart';

/// إصدار البرنامج في pubspec.yaml يجب أن يطابق kAppVersion تمامًا —
/// صفحة التحديثات تعرض kAppVersion، وأي اختلاف يعني رقمًا خاطئًا للمستخدم.
void main() {
  test('pubspec version matches kAppVersion', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)', multiLine: true).firstMatch(pubspec);
    expect(match, isNotNull, reason: 'pubspec.yaml must contain a version: x.y.z line');
    expect(match!.group(1), kAppVersion);
  });
}
