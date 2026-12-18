import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/features/auth/login_scene.dart';
import 'package:playhub_manager/features/auth/login_screen.dart';

void main() {
  test('وجهات طيران اللعيبة: كل واحد لزاويته في 500ms', () {
    const size = Size(1400, 900);
    final byKey = {for (final p in kLoginPlayers) p.keyName: p};
    expect(loginPlayerFlyOffset(byKey['marcelo']!, size).dx, greaterThan(0));
    expect(loginPlayerFlyOffset(byKey['marcelo']!, size).dy, lessThan(0));
    expect(loginPlayerFlyOffset(byKey['aboutrika']!, size).dx, lessThan(0));
    expect(loginPlayerFlyOffset(byKey['aboutrika']!, size).dy, lessThan(0));
    expect(loginPlayerFlyOffset(byKey['ozil']!, size).dx, greaterThan(0));
    expect(loginPlayerFlyOffset(byKey['ozil']!, size).dy, 0);
    expect(loginPlayerFlyOffset(byKey['salah']!, size).dx, lessThan(0));
    expect(loginPlayerFlyOffset(byKey['salah']!, size).dy, 0);
    expect(loginPlayerFlyOffset(byKey['ronaldo']!, size).dx, greaterThan(0));
    expect(loginPlayerFlyOffset(byKey['ronaldo']!, size).dy, greaterThan(0));
    expect(loginPlayerFlyOffset(byKey['messi']!, size).dx, lessThan(0));
    expect(loginPlayerFlyOffset(byKey['messi']!, size).dy, greaterThan(0));
  });

  test('اللعيبة قريبين من الكارت وببهتان خفيف وملامح باينة', () {
    const size = Size(1440, 900);
    final byKey = {for (final p in kLoginPlayers) p.keyName: p};
    final messi = loginPlayerRect(byKey['messi']!, size);
    final ronaldo = loginPlayerRect(byKey['ronaldo']!, size);
    // الحافة الداخلية جنب الكارت (430) مش عند طرف الشاشة.
    expect(messi.right, closeTo(size.width / 2 - 198, 1));
    expect(ronaldo.left, closeTo(size.width / 2 + 198, 1));
    expect(messi.left, greaterThan(0));
    expect(ronaldo.right, lessThan(size.width));
    expect(loginPlayerBaseWidth(size), 270);
    expect(loginPlayerOpacity(byKey['aboutrika']!, 0), .84);
    expect(loginPlayerOpacity(byKey['salah']!, 0), .88);
    expect(loginPlayerOpacity(byKey['messi']!, 0), .92);
  });

  test('مقياس قوة كلمة المرور', () {
    expect(passwordStrength('').$1, 0);
    expect(passwordStrength('abc').$2, 'ضعيفة');
    expect(passwordStrength('abcdef1').$1, greaterThanOrEqualTo(2));
    expect(passwordStrength('Abcdef123!').$2, 'قوية جدًا');
  });

  for (final size in [
    const Size(1440, 900),
    const Size(900, 600),
    const Size(480, 800)
  ]) {
    testWidgets('صفحة الدخول المعتمدة بلا overflow عند $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(
          home: Directionality(
              textDirection: TextDirection.rtl, child: LoginScreen()),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.byKey(const Key('login-controller')), findsOneWidget);
      for (final p in kLoginPlayers) {
        expect(find.byKey(Key('login-player-${p.keyName}')), findsOneWidget);
      }
      expect(find.byKey(const Key('login-username')), findsOneWidget);
      expect(find.byKey(const Key('login-password')), findsOneWidget);
      expect(find.text('قوة كلمة المرور'), findsOneWidget);
      expect(find.byKey(const Key('developer-mode-corner-button')),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
