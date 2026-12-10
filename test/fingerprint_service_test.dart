import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:playhub_manager/services/fingerprint_service.dart';

class FakeAuth extends LocalAuthentication {
  FakeAuth({
    this.canCheck = true,
    this.supported = true,
    this.types = const [BiometricType.fingerprint],
    this.authResult = true,
    this.throwOnCheck = false,
    this.throwOnAuth = false,
    this.throwOnBiometricOnly = false,
  });

  final bool canCheck;
  final bool supported;
  final List<BiometricType> types;
  final bool authResult;
  final bool throwOnCheck;
  final bool throwOnAuth;

  /// يحاكي مكتبة local_auth_windows: ترمي UnsupportedError إن مُرّر
  /// biometricOnly=true (وهذا كان سبب «تعذّرت البصمة» في v1.3.4).
  final bool throwOnBiometricOnly;

  /// آخر خيارات استُدعي بها authenticate (للتأكد مما يُمرَّر فعليًا).
  AuthenticationOptions? seenOptions;

  @override
  Future<bool> get canCheckBiometrics async {
    if (throwOnCheck) throw Exception('MissingPluginException');
    return canCheck;
  }

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => types;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    Iterable<AuthMessages> authMessages = const <AuthMessages>[],
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    seenOptions = options;
    if (throwOnBiometricOnly && options.biometricOnly) {
      throw UnsupportedError("Windows doesn't support the biometricOnly parameter.");
    }
    if (throwOnAuth) throw Exception('auth failed');
    return authResult;
  }
}

void main() {
  test('available when sensor present and fingerprint enrolled', () async {
    final s = FingerprintService(FakeAuth());
    expect(await s.isAvailable(), true);
  });

  test('unavailable when device cannot check biometrics', () async {
    final s = FingerprintService(FakeAuth(canCheck: false));
    expect(await s.isAvailable(), false);
  });

  test('unavailable when device not supported', () async {
    final s = FingerprintService(FakeAuth(supported: false));
    expect(await s.isAvailable(), false);
  });

  test('unavailable when nothing enrolled', () async {
    final s = FingerprintService(FakeAuth(types: const []));
    expect(await s.isAvailable(), false);
  });

  test('unavailable (never throws) when the plugin is missing — Linux', () async {
    final s = FingerprintService(FakeAuth(throwOnCheck: true, throwOnAuth: true));
    expect(await s.isAvailable(), false);
    expect(await s.authenticate(), false);
  });

  test('authenticate passes through success / cancel', () async {
    expect(await FingerprintService(FakeAuth(authResult: true)).authenticate(), true);
    expect(await FingerprintService(FakeAuth(authResult: false)).authenticate(), false);
  });

  test('authenticate returns false (never throws) on plugin error', () async {
    final s = FingerprintService(FakeAuth(throwOnAuth: true));
    expect(await s.authenticate(), false);
  });

  test('v1.3.6: authenticate لا يتأثر بغياب استعادة تركيز النافذة', () async {
    // استعادة التركيز بعد نافذة Hello تتم في finally؛ غياب إضافة
    // window_manager (اختبارات/Linux) لا يغيّر نتيجة التحقق أبدًا —
    // لا استثناء ولا قلب للنتيجة.
    expect(await FingerprintService(FakeAuth(authResult: true)).authenticate(), true);
    expect(await FingerprintService(FakeAuth(authResult: false)).authenticate(), false);
    expect(await FingerprintService(FakeAuth(throwOnAuth: true)).authenticate(), false);
  });

  test('v1.3.5: authenticate لا يمرّر biometricOnly أبدًا — خلل Windows', () async {
    // على Windows مكتبة local_auth_windows ترمي UnsupportedError قبل
    // ظهور أي نافذة إن مُرّر biometricOnly=true؛ فكان v1.3.4 يبتلع
    // الاستثناء ويُظهر «تعذّرت البصمة» رغم عمل Windows Hello نفسه.
    // هذا الاختبار يفشل على الكود القديم وينجح على الإصلاح.
    final fake = FakeAuth(throwOnBiometricOnly: true);
    expect(await FingerprintService(fake).authenticate(), true);
    expect(fake.seenOptions, isNotNull);
    expect(fake.seenOptions!.biometricOnly, isFalse);
  });
}
