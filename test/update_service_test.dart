import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:playhub_manager/services/update_service.dart';

GhRelease sample135Release() => GhRelease.fromJson({
      'tag_name': 'v1.3.5',
      'name': 'PlayHub v1.3.5',
      'prerelease': false,
      'assets': [
        {
          'name': 'PlayHub-Manager-1.3.5-Portable.zip',
          'browser_download_url': 'https://example.com/portable.zip',
        },
        {
          'name': 'PlayHub-Manager-Setup-1.3.5.exe',
          'browser_download_url': 'https://example.com/setup.exe',
        },
        {
          'name': 'PlayHub-Manager-Setup-1.3.5.exe.sha256',
          'browser_download_url': 'https://example.com/setup.exe.sha256',
        },
      ],
    });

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
      // v1.3.9: الإصدار الحالي الآن 1.3.9، فالأحدث منه 1.3.10.
      expect(UpdateService.isNewer('1.3.10'), isTrue);
      expect(UpdateService.isNewer('v1.4.0'), isTrue);
      expect(UpdateService.isNewer(kAppVersion), isFalse);
      expect(UpdateService.isNewer('1.2.9'), isFalse);
    });
  });

  group('stableReleases / latestStable — v1.3.4', () {
    List<GhRelease> sample() => [
          GhRelease.fromJson(
              {'tag_name': 'v1.3.4', 'name': 'v1.3.4', 'prerelease': false}),
          GhRelease.fromJson({
            'tag_name': 'v1.0.6.1',
            'name': 'Mini Max v1.0.6.1',
            'prerelease': true
          }),
          GhRelease.fromJson({
            'tag_name': 'v1.0.6',
            'name': 'Mini Max v1.0.6',
            'prerelease': true
          }),
          GhRelease.fromJson(
              {'tag_name': 'v1.3.3', 'name': 'v1.3.3', 'prerelease': false}),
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

    test(
        'سيناريو الخطأ الميداني: المثبّت 1.3.3 وأحدث مستقر 1.0.6.1 لا يُسمى أحدثًا',
        () {
      // قبل الإصلاح كانت الصفحة تقول «أنت على أحدث إصدار (v1.0.6.1)»
      // والمثبّت أحدث منها. الآن latestStable يعيد null فلا تُعرض تلك الجملة.
      final onlyOldPre = [
        GhRelease.fromJson({'tag_name': 'v1.0.6.1', 'prerelease': true})
      ];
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
        'html_url':
            'https://github.com/mohamed5946/playhub-manager-ai3/releases/tag/v1.3.0',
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
      expect(
          () => UpdateService.fetchReleases(client: client), throwsException);
    });
  });

  group('GhRelease assets — v1.3.5', () {
    test('fromJson يقرأ المرفقات', () {
      final r = sample135Release();
      expect(
        r.assets.map((a) => a.name),
        [
          'PlayHub-Manager-1.3.5-Portable.zip',
          'PlayHub-Manager-Setup-1.3.5.exe',
          'PlayHub-Manager-Setup-1.3.5.exe.sha256',
        ],
      );
    });

    test('setupAsset يختار ملف المثبّت', () {
      expect(UpdateService.setupAsset(sample135Release())?.name,
          'PlayHub-Manager-Setup-1.3.5.exe');
    });

    test('hashAsset يختار ملف البصمة للمثبّت', () {
      final r = sample135Release();
      expect(
        UpdateService.hashAsset(r, UpdateService.setupAsset(r)!)?.name,
        'PlayHub-Manager-Setup-1.3.5.exe.sha256',
      );
    });

    test('بلا ملف تثبيت → null', () {
      final r = GhRelease.fromJson({
        'tag_name': 'v1.3.5',
        'assets': [
          {
            'name': 'x.zip',
            'browser_download_url': 'https://example.com/x.zip'
          },
        ],
      });
      expect(UpdateService.setupAsset(r), isNull);
    });
  });

  group('parseSha256File', () {
    test('صيغة HASH + اسم ملف', () {
      expect(
          UpdateService.parseSha256File(
              '${'a' * 64}  PlayHub-Manager-Setup-1.3.5.exe\n'),
          'a' * 64);
    });

    test('البصمة وحدها (أحرف كبيرة تُطبَّع)', () {
      expect(UpdateService.parseSha256File('${'B' * 64}\n'), 'b' * 64);
    });

    test('محتوى غير صالح → null', () {
      expect(UpdateService.parseSha256File('not a hash'), isNull);
      expect(UpdateService.parseSha256File(''), isNull);
    });
  });

  group('downloadAndVerify — v1.3.5', () {
    test('بصمة مطابقة → ok والملف موجود', () async {
      final bytes = utf8.encode('fake-setup-binary');
      final hash = sha256.convert(bytes).toString();
      final client = MockClient((req) async {
        if (req.url.path.endsWith('.sha256')) {
          return http.Response('$hash  PlayHub-Manager-Setup-1.3.5.exe\n', 200);
        }
        return http.Response.bytes(bytes, 200);
      });
      final dir = await Directory.systemTemp.createTemp('ph135-upd');
      try {
        final r = await UpdateService.downloadAndVerify(sample135Release(),
            client: client, dirOverride: dir.path);
        expect(r.ok, isTrue);
        expect(r.path, isNotNull);
        expect(await File(r.path!).readAsBytes(), bytes);
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('بصمة غير مطابقة → فشل والملف يُحذف', () async {
      final bytes = utf8.encode('fake-setup-binary');
      final client = MockClient((req) async {
        if (req.url.path.endsWith('.sha256')) {
          return http.Response(
              '${'0' * 64}  PlayHub-Manager-Setup-1.3.5.exe\n', 200);
        }
        return http.Response.bytes(bytes, 200);
      });
      final dir = await Directory.systemTemp.createTemp('ph135-upd-bad');
      try {
        final r = await UpdateService.downloadAndVerify(sample135Release(),
            client: client, dirOverride: dir.path);
        expect(r.ok, isFalse);
        expect(r.path, isNull);
        expect(await dir.list().toList(), isEmpty);
      } finally {
        await dir.delete(recursive: true);
      }
    });

    test('بلا بصمة منشورة → فشل دون تنزيل', () async {
      final r0 = GhRelease.fromJson({
        'tag_name': 'v1.3.5',
        'assets': [
          {
            'name': 'PlayHub-Manager-Setup-1.3.5.exe',
            'browser_download_url': 'https://example.com/setup.exe'
          },
        ],
      });
      var hits = 0;
      final client = MockClient((_) async {
        hits++;
        return http.Response.bytes([], 200);
      });
      final dir = await Directory.systemTemp.createTemp('ph135-upd-nohash');
      try {
        final r = await UpdateService.downloadAndVerify(r0,
            client: client, dirOverride: dir.path);
        expect(r.ok, isFalse);
        expect(hits, 0); // لم يُنزَّل شيء
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });
}
