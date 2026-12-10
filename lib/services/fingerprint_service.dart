import 'dart:io' show Platform;

import 'package:local_auth/local_auth.dart';
import 'package:window_manager/window_manager.dart';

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
  ///
  /// ملاحظة (v1.3.6 — خلل الكيبورد): بعد إغلاق نافذة Windows Hello قد
  /// يفقد البرنامج تفعيل نافذته فيتوقف الكيبورد عن الكتابة في كل مكان
  /// حتى إعادة التشغيل؛ لذلك تُعاد النافذة للواجهة وتُفعَّل في `finally`
  /// بعد كل محاولة تحقق — نجحت أم فشلت — فتعود الكتابة فورًا.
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
    } finally {
      await _restoreWindowFocus();
    }
  }

  /// إعادة إظهار نافذة البرنامج وتفعيلها بعد نافذة النظام.
  /// على غير Windows لا شيء يُفعل؛ وأي خطأ (غياب الإضافة في الاختبارات
  /// مثلًا) يُبتلع — الاستعادة تحسين، وليست جزءًا من نتيجة التحقق.
  static Future<void> _restoreWindowFocus() async {
    if (!Platform.isWindows) return;
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (_) {}
  }
}
