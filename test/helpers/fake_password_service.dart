import 'package:playhub_manager/src/data/services/password_service.dart';

/// بديل سريع لخدمة كلمات المرور في اختبارات الواجهة.
///
/// التشفير الحقيقي (Argon2id) يشغّل Isolates لا تعود أبدًا داخل
/// `testWidgets` — فالاختبار هنا يتحقق من مسار الحفظ لا من الخوارزمية
/// نفسها (الخوارزمية مغطاة باختبارات نقية `test()` حيث تعمل الـ Isolates).
class FakePasswordService extends PasswordService {
  @override
  Future<String> hash(String password) async => 'fake-hash:$password';

  @override
  Future<bool> verify(String password, String encoded) async =>
      encoded == 'fake-hash:$password';
}
