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

  /// يطلب تحقق Windows Hello بالبصمة فقط (بدون PIN/باسورد الجهاز كبديل).
  /// يرجع false عند الإلغاء أو الفشل أو غياب الدعم.
  Future<bool> authenticate() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'بصمة الإصبع لفتح حساب الأدمن',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: false,
        ),
      );
    } catch (_) {
      return false;
    }
  }
}
