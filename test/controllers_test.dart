import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/core/theme.dart';
import 'package:playhub_manager/core/widgets.dart';
import 'package:playhub_manager/features/stations/stations_screen.dart';
import 'package:playhub_manager/repos/maintenance_repo.dart';
import 'package:playhub_manager/repos/session_repo.dart';

/// v1.3.1 — أيدي التحكم والأزرار الموحّدة اللون.
void main() {
  group('partitionBgAsset — صورة الدراع على كل البطاقات', () {
    test('indices 0..3 all map to the approved controller image', () {
      for (var i = 0; i <= 3; i++) {
        expect(partitionBgAsset(i), 'assets/images/partition_1.png');
      }
    });

    test('no image beyond the four partitions', () {
      expect(partitionBgAsset(4), isNull);
      expect(partitionBgAsset(-1), isNull);
    });
  });

  group('controller labels and session controllers (pure)', () {
    test('controllerLabel numbers controllers formally', () {
      expect(MaintenanceRepo.controllerLabel('1'), 'يد التحكم 1');
      expect(MaintenanceRepo.controllerLabel(12), 'يد التحكم 12');
    });

    test('sessionControllerIds parses stored JSON, tolerates garbage', () {
      expect(MaintenanceRepo.sessionControllerIds({'controller_ids': '[3, 1]'}), [3, 1]);
      expect(MaintenanceRepo.sessionControllerIds({'controller_ids': null}), isEmpty);
      expect(MaintenanceRepo.sessionControllerIds({}), isEmpty);
      expect(MaintenanceRepo.sessionControllerIds({'controller_ids': 'not-json'}), isEmpty);
    });

    test('sessionControllers prefers the recorded pair', () {
      final all = [
        {'id': 1, 'code': '1', 'partition_id': 1, 'status': 'ok'},
        {'id': 2, 'code': '2', 'partition_id': 1, 'status': 'ok'},
        {'id': 3, 'code': '3', 'partition_id': 2, 'status': 'ok'},
      ];
      final got = MaintenanceRepo.sessionControllers({'controller_ids': '[3, 1]'}, 1, all);
      expect([for (final c in got) c['id']], [3, 1]);
    });

    test('sessionControllers falls back to the partition assignment, max two, numeric order', () {
      final all = [
        {'id': 10, 'code': '10', 'partition_id': 2, 'status': 'ok'},
        {'id': 3, 'code': '3', 'partition_id': 2, 'status': 'ok'},
        {'id': 4, 'code': '4', 'partition_id': 2, 'status': 'ok'},
        {'id': 1, 'code': '1', 'partition_id': 1, 'status': 'ok'},
      ];
      final got = MaintenanceRepo.sessionControllers({}, 2, all);
      expect([for (final c in got) c['code']], ['3', '4']);
    });

    test('sessionControllers is empty when the partition has none assigned', () {
      final all = [
        {'id': 1, 'code': '1', 'partition_id': 1, 'status': 'ok'},
      ];
      expect(MaintenanceRepo.sessionControllers({}, 2, all), isEmpty);
    });
  });

  group('resolveStartControllers — قاعدة v1.3.6 (لاعبون مقابل سليم)', () {
    List<Map<String, Object?>> rows(List<(int, String)> cs) => [
          for (final (id, status) in cs) {'id': id, 'code': '$id', 'status': status},
        ];

    test('لاعب واحد + [معطّل، سليم] يبدأ بالسليم فقط', () {
      expect(
        SessionRepo.resolveStartControllers(
            rows: rows([(1, 'faulty'), (2, 'ok')]), chosenIds: [1, 2], players: 1),
        [2],
      );
    });

    test('لاعبان + [معطّل، سليم] مرفوض', () {
      expect(
        () => SessionRepo.resolveStartControllers(
            rows: rows([(1, 'faulty'), (2, 'ok')]), chosenIds: [1, 2], players: 2),
        throwsException,
      );
    });

    test('لاعب واحد + [معطّل] مرفوض', () {
      expect(
        () => SessionRepo.resolveStartControllers(
            rows: rows([(1, 'faulty')]), chosenIds: [1], players: 1),
        throwsException,
      );
    });

    test('لاعبان + [سليم، سليم] يبدأ بالاثنين', () {
      expect(
        SessionRepo.resolveStartControllers(
            rows: rows([(1, 'ok'), (2, 'ok')]), chosenIds: [1, 2], players: 2),
        [1, 2],
      );
    });

    test('4 لاعبين (Multi) يحتاجان دراعين سليمين فقط لا 4', () {
      expect(
        SessionRepo.resolveStartControllers(
            rows: rows([(1, 'ok'), (2, 'ok')]), chosenIds: [1, 2], players: 4),
        [1, 2],
      );
      expect(
        () => SessionRepo.resolveStartControllers(
            rows: rows([(1, 'faulty'), (2, 'ok')]), chosenIds: [1, 2], players: 4),
        throwsException,
      );
    });

    test('معرّف غير موجود مرفوض', () {
      expect(
        () => SessionRepo.resolveStartControllers(
            rows: rows([(1, 'ok')]), chosenIds: [9], players: 1),
        throwsException,
      );
    });

    test('بلا أيدي مختارة مرفوض', () {
      expect(
        () => SessionRepo.resolveStartControllers(
            rows: rows([(1, 'ok')]), chosenIds: [], players: 1),
        throwsException,
      );
    });
  });

  group('PHButton — one uniform color, no two-tone gradient', () {
    Future<void> pumpButton(WidgetTester tester, BtnKind kind) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 500,
              child: PHButton('زر اختبار', icon: Icons.check_rounded, kind: kind, big: true, expand: true, onTap: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('primary button is solid blue, not a gradient', (tester) async {
      await pumpButton(tester, BtnKind.primary);
      final deco = tester.widget<AnimatedContainer>(find.byType(AnimatedContainer).first).decoration! as BoxDecoration;
      expect(deco.gradient, isNull, reason: 'primary button must not use a gradient (two-tone defect)');
      expect(deco.color, C.blue);
    });

    testWidgets('success button is solid green, not a gradient', (tester) async {
      await pumpButton(tester, BtnKind.success);
      final deco = tester.widget<AnimatedContainer>(find.byType(AnimatedContainer).first).decoration! as BoxDecoration;
      expect(deco.gradient, isNull, reason: 'success button must not use a gradient (two-tone defect)');
      expect(deco.color, C.green);
    });
  });
}
