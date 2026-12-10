import 'package:local_auth/local_auth.dart';

/// بصمة Windows Hello — فتح سريع لحساب الأدمن فقط (v1.3.4).
/// Windows Hello لا يميّز بصمة شخص عن آخر (أي إصبع مسجّل يفتح)، لذلك
/// البصمة للأدمن فقط، والموظفون يبقون على رقم الموظف/كلمة المرور.
/// أي غياب للدعم (لا مستشعر، لا Hello، Linux بدون إضافة) = غير متاح، بدون كراش.
class FingerprintService {
  final LocalAuthentication _auth;
  FingerprintService([LocalAuthentication? auth]) : _auth = auth ?? LocalAuthentication();

  /// هل يستطيع هذا الجهاز التحقق بالبصمة؟
  Future<bool> isAvailable() async {
    try {
      if (!await _auth.canCheckBiometrics) return false;
      if (!await _auth.isDeviceSupported()) return false;
      final types = await _auth.getAvailableBiometrics();
      return types.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// يطلب تحقق Windows Hello (بصمة/وجه) من المستخدم.
  /// يرجع false عند الإلغاء أو الفشل أو غياب الدعم.
  ///
  /// ملاحظة مهمة (v1.3.5 — إصلاح خلل v1.3.4): على Windows لا يدعم
  /// `local_auth` خيار `biometricOnly` إطلاقًا — مكتبة
  /// `local_auth_windows` ترمي `UnsupportedError("Windows doesn't support
  /// the biometricOnly parameter.")` قبل أن تظهر أي نافذة، فيُبتلع
  /// الاستثناء هنا فيُعاد `false` فيرى المستخدم «تعذّرت البصمة» رغم أن
  /// Windows Hello نفسه يعمل على الجهاز. لذلك يُستدعى `authenticate`
  /// دائمًا دون ذلك الخيار؛ نافذة Hello نفسها تفضّل البصمة/الوجه، وقد
  /// تعرض PIN الجهاز كبديل داخل نافذة النظام فقط (وهي نافذة النظام
  /// نفسها، وليست كلمة مرور البرنامج).
  Future<bool> authenticate() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'بصمة الإصبع لفتح حساب الأدمن',
        options: const AuthenticationOptions(
          stickyAuth: true,
          useErrorDialogs: false,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
