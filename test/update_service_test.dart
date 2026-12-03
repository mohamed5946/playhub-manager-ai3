import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/features/updates/update_service.dart';

void main() {
  test('مقارنة الإصدارات تفرّق الأحدث من الأقدم', () {
    expect(compareVersions('1.0.2', '1.0.1'), greaterThan(0));
    expect(compareVersions('1.0.1', '1.0.2'), lessThan(0));
    expect(compareVersions('1.0.2', '1.0.2'), 0);
    expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersions('2.0.0', '1.99.99'), greaterThan(0));
    expect(compareVersions('1.0', '1.0.0'), 0);
    expect(compareVersions('1.0.3', '1.0.2'), greaterThan(0));
  });
}
