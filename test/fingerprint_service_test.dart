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
  });

  final bool canCheck;
  final bool supported;
  final List<BiometricType> types;
  final bool authResult;
  final bool throwOnCheck;
  final bool throwOnAuth;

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
}
