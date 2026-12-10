import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:playhub_manager/services/update_service.dart';

void main() {
  group('compareVersions', () {
    test('أحدث / أقدم / متساوٍ', () {
      expect(UpdateService.compareVersions('1.3.0', '1.2.0'), 1);
      expect(UpdateService.compareVersions('1.2.0', '1.3.0'), -1);
      expect(UpdateService.compareVersions('1.3.0', '1.3.0'), 0);
    });

    test('يقبل حرف v في البداية', () {
      expect(UpdateService.compareVersions('v1.3.0', '1.3.0'), 0);
      expect(UpdateService.compareVersions('v2.0.0', '1.9.9'), 1);
    });

    test('مقارنة رقمية لا نصية (10 > 9)', () {
      expect(UpdateService.compareVersions('1.10.0', '1.9.0'), 1);
      expect(UpdateService.compareVersions('1.9.0', '1.10.0'), -1);
    });

    test('أجزاء ناقصة تُعامل كصفر', () {
      expect(UpdateService.compareVersions('1.3', '1.3.0'), 0);
      expect(UpdateService.compareVersions('1.3.1', '1.3'), 1);
    });
  });

  group('isNewer', () {
    test('أحدث من الإصدار الحالي فقط', () {
      expect(UpdateService.isNewer('1.3.5'), isTrue);
      expect(UpdateService.isNewer('v1.4.0'), isTrue);
      expect(UpdateService.isNewer(kAppVersion), isFalse);
      expect(UpdateService.isNewer('1.2.9'), isFalse);
    });
  });

  group('stableReleases / latestStable — v1.3.4', () {
    List<GhRelease> sample() => [
          GhRelease.fromJson({'tag_name': 'v1.3.4', 'name': 'v1.3.4', 'prerelease': false}),
          GhRelease.fromJson({'tag_name': 'v1.0.6.1', 'name': 'Mini Max v1.0.6.1', 'prerelease': true}),
          GhRelease.fromJson({'tag_name': 'v1.0.6', 'name': 'Mini Max v1.0.6', 'prerelease': true}),
          GhRelease.fromJson({'tag_name': 'v1.3.3', 'name': 'v1.3.3', 'prerelease': false}),
        ];

    test('التجريبية تُستبعد من القائمة الرئيسية', () {
      final stable = UpdateService.stableReleases(sample());
      expect(stable.map((r) => r.tag), ['v1.3.4', 'v1.3.3']);
    });

    test('الأحدث هو أحدث إصدار مستقر — لا إصدار تجريبي ولا أقدم', () {
      expect(UpdateService.latestStable(sample())?.tag, 'v1.3.4');
    });

    test('لا إصدار مستقر → null (لا يُقال إن تجريبيًا هو الأحدث)', () {
      final onlyPre = [
        GhRelease.fromJson({'tag_name': 'v1.0.6.1', 'prerelease': true}),
        GhRelease.fromJson({'tag_name': 'v2.0.0-beta', 'prerelease': true}),
      ];
      expect(UpdateService.latestStable(onlyPre), isNull);
      expect(UpdateService.stableReleases(onlyPre), isEmpty);
    });

    test('الأحدث يُحسب بالمقارنة الرقمية لا بترتيب الإرجاع', () {
      final shuffled = [
        GhRelease.fromJson({'tag_name': 'v1.3.3', 'prerelease': false}),
        GhRelease.fromJson({'tag_name': 'v1.3.4', 'prerelease': false}),
      ];
      expect(UpdateService.latestStable(shuffled)?.tag, 'v1.3.4');
    });

    test('سيناريو الخطأ الميداني: المثبّت 1.3.3 وأحدث مستقر 1.0.6.1 لا يُسمى أحدثًا', () {
      // قبل الإصلاح كانت الصفحة تقول «أنت على أحدث إصدار (v1.0.6.1)»
      // والمثبّت أحدث منها. الآن latestStable يعيد null فلا تُعرض تلك الجملة.
      final onlyOldPre = [GhRelease.fromJson({'tag_name': 'v1.0.6.1', 'prerelease': true})];
      expect(UpdateService.latestStable(onlyOldPre), isNull);
      expect(UpdateService.compareVersions('1.3.3', '1.0.6.1'), 1);
    });
  });

  group('GhRelease.fromJson', () {
    test('يقرأ حقول GitHub كاملة', () {
      final r = GhRelease.fromJson({
        'tag_name': 'v1.3.0',
        'name': 'PlayHub v1.3.0',
        'body': 'ملاحظات الإصدار',
        'html_url': 'https://github.com/mohamed5946/playhub-manager-ai3/releases/tag/v1.3.0',
        'published_at': '2026-12-09T15:00:00Z',
        'prerelease': false,
      });
      expect(r.tag, 'v1.3.0');
      expect(r.name, 'PlayHub v1.3.0');
      expect(r.body, 'ملاحظات الإصدار');
      expect(r.url, contains('releases/tag/v1.3.0'));
      expect(r.publishedAt, isNotNull);
      expect(r.prerelease, isFalse);
    });

    test('حقول ناقصة لا تكسر القراءة', () {
      final r = GhRelease.fromJson({'tag_name': 'v1.3.0'});
      expect(r.tag, 'v1.3.0');
      expect(r.name, 'v1.3.0');
      expect(r.body, '');
      expect(r.url, '');
      expect(r.publishedAt, isNull);
    });
  });

  group('fetchReleases', () {
    test('يفسّر قائمة releases من GitHub', () async {
      final body = jsonEncode([
        {
          'tag_name': 'v1.3.0',
          'name': 'v1.3.0',
          'body': 'جديد',
          'html_url': 'https://example.com/r1',
          'published_at': '2026-12-09T15:00:00Z',
          'prerelease': false,
        },
        {
          'tag_name': 'v1.2.0',
          'name': 'v1.2.0',
          'body': 'قديم',
          'html_url': 'https://example.com/r2',
          'published_at': '2026-12-08T15:00:00Z',
          'prerelease': false,
        },
      ]);
      final client = MockClient((_) async => http.Response.bytes(
            utf8.encode(body),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ));
      final releases = await UpdateService.fetchReleases(client: client);
      expect(releases, hasLength(2));
      expect(releases.first.tag, 'v1.3.0');
      expect(releases.last.tag, 'v1.2.0');
    });

    test('كود غير 200 يرمي استثناءً', () async {
      final client = MockClient((_) async => http.Response('not found', 404));
      expect(() => UpdateService.fetchReleases(client: client), throwsException);
    });
  });
}
