import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/format.dart';

/// v1.3.2 — الساعة بنظام 12 ساعة في كل مكان يظهر فيه الوقت، لا 24 ساعة.
void main() {
  test('fmtTime is 12-hour with Arabic AM/PM marker', () {
    final morning = DateTime(2026, 12, 9, 9, 5).millisecondsSinceEpoch;
    final afternoon = DateTime(2026, 12, 9, 17, 30).millisecondsSinceEpoch;
    final midnight = DateTime(2026, 12, 9, 0, 7).millisecondsSinceEpoch;
    final noon = DateTime(2026, 12, 9, 12, 0).millisecondsSinceEpoch;
    expect(fmtTime(morning), '09:05 ص');
    expect(fmtTime(afternoon), '05:30 م');
    expect(fmtTime(midnight), '12:07 ص');
    expect(fmtTime(noon), '12:00 م');
  });

  test('fmtDateTime uses the 12-hour time', () {
    final t = DateTime(2026, 12, 9, 17, 33).millisecondsSinceEpoch;
    // v1.3.7: التاريخ باسم الشهر بدل yyyy/MM/dd الملتبسة.
    expect(fmtDateTime(t), '9 ديسمبر 2026 · 05:33 م');
  });
}
