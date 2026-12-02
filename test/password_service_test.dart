import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/data/services/password_service.dart';

void main() {
  final service = PasswordService();

  test('يُخزّن كلمة المرور بصيغة Argon2id مشفّرة الاتجاه الواحد', () async {
    final hash = await service.hash('PlayHub-2026');

    expect(hash.startsWith(r'$argon2id$'), isTrue);
    expect(hash.contains('v=19'), isTrue);
    expect(hash.contains('m=19456'), isTrue);
    expect(hash.contains('PlayHub'), isFalse);
  });

  test('يتحقّق من كلمة المرور الصحيحة ويرفض الخاطئة', () async {
    final hash = await service.hash('PlayHub-2026');

    expect(await service.verify('PlayHub-2026', hash), isTrue);
    expect(await service.verify('playhub-2026', hash), isFalse);
    expect(await service.verify('', hash), isFalse);
  });

  test('كل ملح ينتج نصًا مختلفًا لنفس كلمة المرور', () async {
    final first = await service.hash('PlayHub-2026');
    final second = await service.hash('PlayHub-2026');

    expect(first, isNot(second));
    expect(await service.verify('PlayHub-2026', first), isTrue);
    expect(await service.verify('PlayHub-2026', second), isTrue);
  });

  test('يرفض نصًا مشوّهًا بدل رمي استثناء', () async {
    expect(await service.verify('PlayHub', 'broken'), isFalse);
    expect(await service.verify('PlayHub', r'$argon2id$v=19$m=1,t=1,p=1'),
        isFalse);
  });
}
