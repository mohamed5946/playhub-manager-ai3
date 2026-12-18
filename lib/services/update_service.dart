import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../data/database.dart';

/// إصدار البرنامج الحالي — يُحدَّث مع version في pubspec.yaml
/// (يتحقق من تطابقهما اختبار test/version_test.dart).
const String kAppVersion = '1.3.9';
const String kRepoOwner = 'mohamed5946';
const String kRepoName = 'playhub-manager-ai3';

/// ملف مرفق بإصدار GitHub (اسم + رابط التنزيل المباشر).
class GhReleaseAsset {
  final String name;
  final String downloadUrl;
  const GhReleaseAsset({required this.name, required this.downloadUrl});

  factory GhReleaseAsset.fromJson(Map<String, dynamic> j) => GhReleaseAsset(
        name: '${j['name'] ?? ''}',
        downloadUrl: '${j['browser_download_url'] ?? ''}',
      );
}

class GhRelease {
  final String tag;
  final String name;
  final String body;
  final String url;
  final DateTime? publishedAt;
  final bool prerelease;
  final List<GhReleaseAsset> assets;
  const GhRelease({
    required this.tag,
    required this.name,
    required this.body,
    required this.url,
    this.publishedAt,
    this.prerelease = false,
    this.assets = const [],
  });

  factory GhRelease.fromJson(Map<String, dynamic> j) => GhRelease(
        tag: '${j['tag_name'] ?? ''}',
        name: '${j['name'] ?? j['tag_name'] ?? ''}',
        body: '${j['body'] ?? ''}',
        url: '${j['html_url'] ?? ''}',
        publishedAt: j['published_at'] == null ? null : DateTime.tryParse('${j['published_at']}'),
        prerelease: j['prerelease'] == true,
        assets: [
          for (final a in (j['assets'] as List? ?? const []))
            if (a is Map<String, dynamic>) GhReleaseAsset.fromJson(a),
        ],
      );
}

/// التحديثات من GitHub Releases — قراءة الإصدارات، وتنزيل المثبّت داخل
/// البرنامج مع التحقق من بصمته SHA-256 قبل عرضه للتثبيت (v1.3.5).
/// لا تثبيت صامت: بعد التحقق يُعرض زر «تثبيت الآن» يشغّل المثبّت
/// ويغلق البرنامج؛ المثبّت نفسه هو من يثبّت.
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

  /// وسم أحدث إصدار مستقر أحدث من الحالي، أو null — لفحص صامت عند الفتح.
  static String? newerStableTag(List<GhRelease> all) {
    final latest = latestStable(all);
    return (latest != null && isNewer(latest.tag)) ? latest.tag : null;
  }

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

  // ===== التنزيل داخل البرنامج + التحقق SHA-256 (v1.3.5) =====

  /// ملف المثبّت في الإصدار: `PlayHub-Manager-Setup-<الإصدار>.exe`،
  /// أو أي ملف exe يحوي 'Setup' كبديل. null إن لم يوجد ملف تثبيت.
  static GhReleaseAsset? setupAsset(GhRelease release) {
    final version = release.tag.replaceFirst(RegExp(r'^v'), '');
    final exact = 'PlayHub-Manager-Setup-$version.exe';
    for (final a in release.assets) {
      if (a.name == exact && a.downloadUrl.isNotEmpty) return a;
    }
    for (final a in release.assets) {
      if (a.name.toLowerCase().endsWith('.exe') &&
          a.name.toLowerCase().contains('setup') &&
          a.downloadUrl.isNotEmpty) {
        return a;
      }
    }
    return null;
  }

  /// ملف البصمة المنشورة للمثبّت: `<اسم المثبّت>.sha256`.
  static GhReleaseAsset? hashAsset(GhRelease release, GhReleaseAsset setup) {
    for (final a in release.assets) {
      if (a.name == '${setup.name}.sha256' && a.downloadUrl.isNotEmpty) return a;
    }
    for (final a in release.assets) {
      if (a.name.startsWith(setup.name) && a.name.endsWith('.sha256') && a.downloadUrl.isNotEmpty) {
        return a;
      }
    }
    return null;
  }

  /// يفسّر محتوى ملف `.sha256` المنشور (صيغة `HASH  FILENAME` أو
  /// البصمة وحدها) — يعيد البصمة بصيغة صغيرة، أو null إن لم توجد بصمة صالحة.
  static String? parseSha256File(String content) {
    final token = content.trim().split(RegExp(r'\s+')).firstOrNull;
    if (token == null) return null;
    final lower = token.toLowerCase();
    return RegExp(r'^[0-9a-f]{64}$').hasMatch(lower) ? lower : null;
  }

  /// بصمة SHA-256 لملف محلي.
  static Future<String> sha256OfFile(File file) async {
    final bytes = await file.readAsBytes();
    return sha256.convert(bytes).toString();
  }

  /// ينزّل ملفًا مع تقدّم (المستلم / الإجمالي إن عُرف) إلى `savePath`.
  static Future<void> downloadToFile({
    required String url,
    required String savePath,
    http.Client? client,
    void Function(int received, int? total)? onProgress,
    Duration timeout = const Duration(minutes: 10),
  }) async {
    final c = client ?? http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url));
      final res = await c.send(req).timeout(timeout);
      if (res.statusCode != 200) throw Exception('التنزيل رد بالكود ${res.statusCode}');
      final sink = File(savePath).openWrite();
      var received = 0;
      try {
        await for (final chunk in res.stream) {
          received += chunk.length;
          sink.add(chunk);
          onProgress?.call(received, res.contentLength);
        }
      } finally {
        await sink.close();
      }
    } finally {
      if (client == null) c.close();
    }
  }

  /// ينزّل مثبّت إصدار ويتحقق من بصمته SHA-256 مقابل الملف المنشور.
  /// يعيد (نجاح، مسار الملف المنزَّل، رسالة الخطأ).
  /// - بلا ملف تثبيت أو بلا بصمة منشورة: فشل دون تنزيل (لا تثبيت بلا تحقق).
  /// - بصمة غير مطابقة: يُحذف الملف المنزَّل فورًا.
  /// `dirOverride` يحدد مجلد التنزيل (للاختبارات فقط).
  static Future<({bool ok, String? path, String? error})> downloadAndVerify(
    GhRelease release, {
    http.Client? client,
    void Function(int received, int? total)? onProgress,
    String? dirOverride,
  }) async {
    final setup = setupAsset(release);
    if (setup == null) {
      return (ok: false, path: null, error: 'لا يوجد ملف تثبيت في هذا الإصدار — افتح صفحة الإصدار للتنزيل يدويًا');
    }
    final hashFile = hashAsset(release, setup);
    if (hashFile == null) {
      return (ok: false, path: null, error: 'لا توجد بصمة تحقق (SHA-256) منشورة لهذا الإصدار — لن يُنزَّل التحديث دون تحقق');
    }
    final dir = dirOverride ??
        (await getDownloadsDirectory())?.path ??
        Directory.systemTemp.path;
    final savePath = p.join(dir, setup.name);
    try {
      await downloadToFile(url: setup.downloadUrl, savePath: savePath, client: client, onProgress: onProgress);
      final c = client ?? http.Client();
      String hashContent;
      try {
        final r = await c.get(Uri.parse(hashFile.downloadUrl)).timeout(const Duration(seconds: 15));
        if (r.statusCode != 200) throw Exception('بصمة التحقق ردت بالكود ${r.statusCode}');
        hashContent = r.body;
      } finally {
        if (client == null) c.close();
      }
      final expected = parseSha256File(hashContent);
      if (expected == null) {
        await File(savePath).delete().catchError((_) => File(savePath));
        return (ok: false, path: null, error: 'ملف البصمة المنشور غير صالح — حُذف الملف المنزَّل');
      }
      final actual = await sha256OfFile(File(savePath));
      if (actual != expected) {
        await File(savePath).delete().catchError((_) => File(savePath));
        return (ok: false, path: null, error: 'فشل التحقق من التحديث — الملف المنزَّل لا يطابق البصمة المنشورة، وحُذف');
      }
      return (ok: true, path: savePath, error: null);
    } catch (e) {
      await File(savePath).delete().catchError((_) => File(savePath));
      return (ok: false, path: null, error: 'تعذّر تنزيل التحديث — تحقق من الإنترنت ثم أعد المحاولة');
    }
  }

  /// يشغّل المثبّت المنزَّل ويغلق البرنامج (المثبّت لا يستطيع الكتابة
  /// فوق ملف exe يعمل). يُستدعى بعد التحقق فقط.
  static Future<void> installAndExit(String setupPath) async {
    try {
      await AppDb.close();
    } catch (_) {
      // إغلاق قاعدة البيانات اختياري — الخروج يتم في كل الأحوال.
    }
    await Process.start(setupPath, const [], runInShell: true, mode: ProcessStartMode.detached);
    exit(0);
  }
}
