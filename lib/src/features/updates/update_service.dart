import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import '../../data/services/audit_service.dart';
import '../../data/services/diagnostics_service.dart';
import '../../data/models/diagnostics_entry.dart';

/// معلومات إصدار أحدث من GitHub Releases.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.releaseName,
    required this.publishedAt,
    required this.sizeBytes,
    required this.sha256,
  });

  /// رقم الإصدار بدون حرف v — مثال: 1.0.4.
  final String version;
  final String downloadUrl;
  final String releaseName;
  final DateTime publishedAt;

  /// حجم ملف المثبّت بالبايت كما أعلنه GitHub — يُتحقق منه بعد التنزيل.
  final int sizeBytes;

  /// بصمة SHA-256 المنشورة مع الإصدار (ملف .sha256) — تُتحقق بعد التنزيل.
  final String sha256;
}

/// نتيجة فحص التحديث — مميزة بدل null الغامض (W-65):
/// بلا إنترنت، بلا ملف مثبّت، محدَّث، أو متاح.
enum UpdateCheckStatus { upToDate, updateAvailable, noAsset, offline, error }

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.status,
    this.info,
    this.message,
  });

  final UpdateCheckStatus status;
  final UpdateInfo? info;
  final String? message;
}

/// مقارنة أرقام إصدارات (1.0.2 < 1.0.3) — تُختبر وحدويًا.
int compareVersions(String a, String b) {
  final aParts = a.split('.').map((part) => int.tryParse(part) ?? 0).toList();
  final bParts = b.split('.').map((part) => int.tryParse(part) ?? 0).toList();
  final length = aParts.length > bParts.length ? aParts.length : bParts.length;
  for (var i = 0; i < length; i++) {
    final aValue = i < aParts.length ? aParts[i] : 0;
    final bValue = i < bParts.length ? bParts[i] : 0;
    if (aValue != bValue) {
      return aValue.compareTo(bValue);
    }
  }
  return 0;
}

/// يفحص إصدارات GitHub وينزّل المثبّت الجديد ويشغّله.
///
/// بسيط ومتعمّد: لا مكتبات خارجية — HttpClient من dart:io فقط.
/// لا يلمس قاعدة البيانات ولا يغيّر أي إعدادات.
/// المثبّت لا يُشغَّل أبدًا قبل التحقق من حجمه وبصمته (W-18)،
/// ولا يُنزَّل أبدًا أثناء جلسات نشطة (W-19)،
/// وكل فحص وتنزيل وتثبيت يُسجَّل في التدقيق (W-21).
class UpdateService {
  static const String releasesApi =
      'https://api.github.com/repos/mohamed5946/playhub-manager-ai3/releases';

  /// اسم ملف المثبّت بالضبط كما ينشره GitHub — لا أول ملف exe يقابلنا.
  static const String installerFileName = 'PlayHub.Manager.-.Mini.Max.AI.exe';

  final HttpClient _client;
  final AuditService? _audit;
  final DiagnosticsService? _diagnostics;

  UpdateService({
    HttpClient? client,
    AuditService? audit,
    DiagnosticsService? diagnostics,
  })  : _client = client ?? HttpClient(),
        _audit = audit,
        _diagnostics = diagnostics;

  /// أحدث إصدار منشور مع بصمته وحجمه — الحالة تُحسب مقابل
  /// [currentVersion]: متاح، أو أنت على الأحدث.
  Future<UpdateCheckResult> checkForUpdate({
    required String currentVersion,
  }) async {
    Map<String, Object?> json;
    try {
      final request = await _client.getUrl(Uri.parse(releasesApi));
      request.headers.set('Accept', 'application/vnd.github+json');
      request.headers.set('User-Agent', 'PlayHub-Manager-Updater');
      final response = await request.close().timeout(
            const Duration(seconds: 20),
          );
      if (response.statusCode != HttpStatus.ok) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          message: 'خوادم التحديث ردّت بالحالة ${response.statusCode}',
        );
      }
      final body = await response.transform(utf8.decoder).join();
      // قائمة الإصدارات — الأحدث أولًا، وتشمل الإصدارات التجريبية
      // (prereleases) التي يتجاهلها مسار /releases/latest.
      final releases = jsonDecode(body) as List<Object?>;
      if (releases.isEmpty) {
        return const UpdateCheckResult(
          status: UpdateCheckStatus.noAsset,
          message: 'لا يوجد إصدار منشور',
        );
      }
      json = releases.first as Map<String, Object?>;
    } on SocketException {
      return const UpdateCheckResult(
        status: UpdateCheckStatus.offline,
        message: 'لا يوجد اتصال بالإنترنت',
      );
    } catch (error) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        message: 'تعذّر فحص التحديث: $error',
      );
    }

    final tag = (json['tag_name'] as String? ?? '').trim();
    if (tag.isEmpty) {
      return const UpdateCheckResult(
        status: UpdateCheckStatus.noAsset,
        message: 'لا يوجد إصدار منشور',
      );
    }
    final version = tag.startsWith('v') ? tag.substring(1) : tag;
    final assets = (json['assets'] as List?) ?? const <Object?>[];
    Map<String, Object?>? installerAsset;
    String? checksumUrl;
    for (final asset in assets) {
      final assetMap = asset as Map<String, Object?>;
      final name = assetMap['name'] as String? ?? '';
      if (name == installerFileName) {
        installerAsset = assetMap;
      } else if (name == '$installerFileName.sha256') {
        checksumUrl = assetMap['browser_download_url'] as String?;
      }
    }
    if (installerAsset == null) {
      return const UpdateCheckResult(
        status: UpdateCheckStatus.noAsset,
        message: 'الإصدار المنشور بلا ملف مثبّت',
      );
    }
    if (checksumUrl == null) {
      return const UpdateCheckResult(
        status: UpdateCheckStatus.noAsset,
        message: 'الإصدار المنشور بلا ملف تحقق (SHA-256) — لن يُحدَّث',
      );
    }

    final sha256 = await _downloadChecksum(checksumUrl);
    if (sha256 == null) {
      return const UpdateCheckResult(
        status: UpdateCheckStatus.error,
        message: 'تعذّر تنزيل ملف التحقق (SHA-256)',
      );
    }

    return UpdateCheckResult(
      status: compareVersions(version, currentVersion) > 0
          ? UpdateCheckStatus.updateAvailable
          : UpdateCheckStatus.upToDate,
      info: UpdateInfo(
        version: version,
        downloadUrl:
            installerAsset['browser_download_url'] as String? ?? '',
        releaseName: (json['name'] as String?) ?? tag,
        publishedAt:
            DateTime.tryParse(json['published_at'] as String? ?? '') ??
                DateTime.now(),
        sizeBytes: (installerAsset['size'] as num?)?.toInt() ?? 0,
        sha256: sha256,
      ),
    );
  }

  /// ينزّل ملف البصمة الصغير ويعيد أول بصمة سداسية عشرية فيه.
  Future<String?> _downloadChecksum(String url) async {
    try {
      final request = await _client.getUrl(Uri.parse(url));
      request.headers.set('User-Agent', 'PlayHub-Manager-Updater');
      final response = await request.close().timeout(
            const Duration(seconds: 20),
          );
      if (response.statusCode != HttpStatus.ok) {
        return null;
      }
      final body = await response.transform(utf8.decoder).join();
      final match = RegExp(r'[0-9a-fA-F]{64}').firstMatch(body);
      return match?.group(0)?.toLowerCase();
    } catch (_) {
      return null;
    }
  }

  /// ينزّل المثبّت إلى مجلد Temp باسم فريد، ويتحقق من حجمه وبصمته،
  /// ثم يشغّله ويغلق البرنامج حتى يتمكن المثبّت من استبدال الملفات.
  ///
  /// يرفض التنزيل أثناء جلسات نشطة (W-19) — يُمرَّر [hasActiveSessions]
  /// من الواجهة. ملف فشل التحقق يُحذف فورًا ولا يُشغَّل أبدًا (W-18).
  /// يُعيد مسار الملف المنزّل.
  Future<String> downloadAndLaunch(
    UpdateInfo info, {
    void Function(int received, int total)? onProgress,
    Future<bool> Function()? hasActiveSessions,
  }) async {
    if (hasActiveSessions != null && await hasActiveSessions()) {
      await _diagnostics?.log(
        level: DiagnosticsLevel.warning,
        category: 'update',
        message: 'رُفض التحديث لوجود جلسات نشطة',
        details: 'الإصدار المطلوب: ${info.version}',
      );
      throw StateError(
        'يوجد جلسات نشطة — أنهِ الجلسات وادفع أولًا ثم حدّث',
      );
    }

    final tempDir = Directory.systemTemp;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final fileName = 'PlayHub-Manager-Update-${info.version}-$stamp.exe';
    final file = File('${tempDir.path}/$fileName');
    try {
      final request = await _client.getUrl(Uri.parse(info.downloadUrl));
      request.headers.set('User-Agent', 'PlayHub-Manager-Updater');
      final response = await request.close().timeout(
            const Duration(seconds: 30),
          );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          'تعذّر تنزيل المثبّت (HTTP ${response.statusCode})',
        );
      }
      final total = response.contentLength;
      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in response) {
        received += chunk.length;
        sink.add(chunk);
        onProgress?.call(received, total);
      }
      await sink.close();

      await _verifyDownloaded(file, info);
    } catch (error) {
      if (await file.exists()) {
        await file.delete();
      }
      await _audit?.record(
        action: 'فشل التحديث',
        entityType: 'update',
        details: 'الإصدار ${info.version}: $error',
      );
      rethrow;
    }

    await _audit?.record(
      action: 'تنزيل تحديث',
      entityType: 'update',
      details: 'الإصدار ${info.version} — تم التحقق من الحجم والبصمة',
    );
    await Process.start(
      file.path,
      <String>[],
      mode: ProcessStartMode.detached,
    );
    return file.path;
  }

  /// التحقق من حجم الملف المنزّل وبصمته — يرمي عند أي اختلاف.
  Future<void> _verifyDownloaded(File file, UpdateInfo info) async {
    final bytes = await file.readAsBytes();
    if (info.sizeBytes > 0 && bytes.length != info.sizeBytes) {
      throw StateError(
        'حجم الملف المنزّل (${bytes.length}) لا يطابق حجم الإصدار '
        '(${info.sizeBytes}) — الملف تالف أو غير مكتمل',
      );
    }
    final hash = await Sha256().hash(bytes);
    final actual = hash.bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    if (actual != info.sha256.toLowerCase()) {
      throw StateError(
        'بصمة الملف المنزّل لا تطابق البصمة المنشورة — الملف مرفوض',
      );
    }
  }

  /// يُستدعى عند بدء التشغيل: إن تغيّر الإصدار عن آخر تشغيل مسجّل،
  /// يُسجَّل تثبيت التحديث في التدقيق (W-21) — فالتثبيت نفسه
  /// يحدث بعد إغلاق البرنامج، ولا سبيل لتدقيقه إلا عند التشغيل التالي.
  Future<void> recordInstalledIfUpgraded({
    required String previousVersion,
    required String currentVersion,
  }) async {
    if (previousVersion.isEmpty || previousVersion == currentVersion) {
      return;
    }
    if (compareVersions(currentVersion, previousVersion) <= 0) {
      return;
    }
    await _audit?.record(
      action: 'تثبيت تحديث',
      entityType: 'update',
      details: 'من $previousVersion إلى $currentVersion',
    );
  }
}
