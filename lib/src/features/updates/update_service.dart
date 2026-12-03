import 'dart:convert';
import 'dart:io';

/// معلومات إصدار أحدث من GitHub Releases.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.releaseName,
    required this.publishedAt,
  });

  /// رقم الإصدار بدون حرف v — مثال: 1.0.3.
  final String version;
  final String downloadUrl;
  final String releaseName;
  final DateTime publishedAt;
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
class UpdateService {
  static const String releasesApi =
      'https://api.github.com/repos/mohamed5946/playhub-manager-ai3/releases/latest';

  final HttpClient _client;

  UpdateService({HttpClient? client}) : _client = client ?? HttpClient();

  /// أحدث إصدار منشور — null لو لم يوجد إصدار أو تعذّر الاتصال.
  Future<UpdateInfo?> checkForUpdate() async {
    final request = await _client.getUrl(Uri.parse(releasesApi));
    request.headers.set('Accept', 'application/vnd.github+json');
    request.headers.set('User-Agent', 'PlayHub-Manager-Updater');
    final response = await request.close().timeout(
          const Duration(seconds: 20),
        );
    if (response.statusCode != HttpStatus.ok) {
      return null;
    }
    final body = await response.transform(utf8.decoder).join();
    final json = jsonDecode(body) as Map<String, Object?>;
    final tag = (json['tag_name'] as String? ?? '').trim();
    if (tag.isEmpty) {
      return null;
    }
    final version = tag.startsWith('v') ? tag.substring(1) : tag;
    final assets = (json['assets'] as List?) ?? const <Object?>[];
    String? downloadUrl;
    for (final asset in assets) {
      final assetMap = asset as Map<String, Object?>;
      final name = assetMap['name'] as String? ?? '';
      if (name.toLowerCase().endsWith('.exe')) {
        downloadUrl = assetMap['browser_download_url'] as String?;
        break;
      }
    }
    if (downloadUrl == null) {
      return null;
    }
    return UpdateInfo(
      version: version,
      downloadUrl: downloadUrl,
      releaseName: (json['name'] as String?) ?? tag,
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }

  /// ينزّل المثبّت إلى مجلد Temp ويشغّله، ثم يغلق البرنامج
  /// حتى يتمكن المثبّت من استبدال الملفات.
  /// يُعيد مسار الملف المنزّل.
  Future<String> downloadAndLaunch(
    UpdateInfo info, {
    void Function(int received, int total)? onProgress,
  }) async {
    final tempDir = Directory.systemTemp;
    final fileName = 'PlayHub-Manager-Update-${info.version}.exe';
    final file = File('${tempDir.path}/$fileName');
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
    await Process.start(
      file.path,
      <String>[],
      mode: ProcessStartMode.detached,
    );
    return file.path;
  }
}
