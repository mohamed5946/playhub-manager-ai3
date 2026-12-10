import 'dart:convert';
import 'package:http/http.dart' as http;

/// إصدار البرنامج الحالي — يُحدَّث مع version في pubspec.yaml
/// (يتحقق من تطابقهما اختبار test/version_test.dart).
const String kAppVersion = '1.3.4';
const String kRepoOwner = 'mohamed5946';
const String kRepoName = 'playhub-manager-ai3';

class GhRelease {
  final String tag;
  final String name;
  final String body;
  final String url;
  final DateTime? publishedAt;
  final bool prerelease;
  const GhRelease({
    required this.tag,
    required this.name,
    required this.body,
    required this.url,
    this.publishedAt,
    this.prerelease = false,
  });

  factory GhRelease.fromJson(Map<String, dynamic> j) => GhRelease(
        tag: '${j['tag_name'] ?? ''}',
        name: '${j['name'] ?? j['tag_name'] ?? ''}',
        body: '${j['body'] ?? ''}',
        url: '${j['html_url'] ?? ''}',
        publishedAt: j['published_at'] == null ? null : DateTime.tryParse('${j['published_at']}'),
        prerelease: j['prerelease'] == true,
      );
}

/// التحديثات من GitHub Releases — قراءة فقط، لا تثبيت تلقائي.
class UpdateService {
  static Future<List<GhRelease>> fetchReleases({
    http.Client? client,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final c = client ?? http.Client();
    try {
      final r = await c
          .get(Uri.parse('https://api.github.com/repos/$kRepoOwner/$kRepoName/releases?per_page=20'))
          .timeout(timeout);
      if (r.statusCode != 200) throw Exception('GitHub رد بالكود ${r.statusCode}');
      final list = jsonDecode(r.body) as List;
      return list.map((e) => GhRelease.fromJson(e as Map<String, dynamic>)).toList();
    } finally {
      if (client == null) c.close();
    }
  }

  /// مقارنة إصدارين (تقبل 'v' في البداية): -1 أقدم، 0 يساوي، 1 أحدث.
  static int compareVersions(String a, String b) {
    List<int> parts(String v) => v
        .trim()
        .replaceFirst(RegExp(r'^v'), '')
        .split('.')
        .map((e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < 3; i++) {
      final xi = i < x.length ? x[i] : 0;
      final yi = i < y.length ? y[i] : 0;
      if (xi != yi) return xi > yi ? 1 : -1;
    }
    return 0;
  }

  static bool isNewer(String tag) => compareVersions(tag, kAppVersion) > 0;

  /// الإصدارات المستقرة فقط — التجريبية (prerelease) لا تظهر في القائمة
  /// الرئيسية ولا تُحسب كأحدث إصدار (v1.3.4).
  static List<GhRelease> stableReleases(List<GhRelease> all) =>
      [for (final r in all) if (!r.prerelease) r];

  /// أحدث إصدار مستقر (بالمقارنة الرقمية، لا بترتيب الإرجاع)، أو null إن لم
  /// يُنشر أي إصدار مستقر بعد.
  static GhRelease? latestStable(List<GhRelease> all) {
    GhRelease? best;
    for (final r in stableReleases(all)) {
      if (best == null || compareVersions(r.tag, best.tag) > 0) best = r;
    }
    return best;
  }
}
