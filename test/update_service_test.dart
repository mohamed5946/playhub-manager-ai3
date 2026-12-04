import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:playhub_manager/src/features/updates/update_service.dart';

/// عميل HTTP مزيّف يردّ بملف JSON جاهز حسب الرابط المطلوب.
class _FakeHttpHeaders implements HttpHeaders {
  final _values = <String, List<String>>{};

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name.toLowerCase()] = <String>[value.toString()];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  _FakeHttpClientRequest(this._response);

  final HttpClientResponse _response;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  Future<HttpClientResponse> close() async => _response;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeHttpClientResponse({required this.statusCode, required String body})
      : _bytes = utf8.encode(body);

  final List<int> _bytes;

  @override
  final int statusCode;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) =>
      Stream<List<int>>.value(_bytes).listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient(this._handler);

  final HttpClientResponse Function(Uri url) _handler;
  final List<Uri> requestedUrls = <Uri>[];

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    requestedUrls.add(url);
    return _FakeHttpClientRequest(_handler(url));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _installerName = 'PlayHub.Manager.-.Mini.Max.AI.exe';
const _installerUrl =
    'https://github.com/mohamed5946/playhub-manager-ai3/releases/download/v1.0.6/PlayHub.Manager.-.Mini.Max.AI.exe';
const _checksumUrl =
    'https://github.com/mohamed5946/playhub-manager-ai3/releases/download/v1.0.6/PlayHub.Manager.-.Mini.Max.AI.exe.sha256';
const _sha256 =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

Map<String, Object?> _release({
  String tag = 'v1.0.6',
  bool prerelease = true,
  bool withInstaller = true,
  bool withChecksum = true,
}) {
  final assets = <Map<String, Object?>>[];
  if (withInstaller) {
    assets.add(<String, Object?>{
      'name': _installerName,
      'browser_download_url': _installerUrl,
      'size': 123456,
    });
  }
  if (withChecksum) {
    assets.add(<String, Object?>{
      'name': '$_installerName.sha256',
      'browser_download_url': _checksumUrl,
      'size': 80,
    });
  }
  return <String, Object?>{
    'tag_name': tag,
    'name': 'PlayHub Manager v1.0.6',
    'prerelease': prerelease,
    'published_at': '2026-12-04T10:00:00Z',
    'assets': assets,
  };
}

UpdateService _serviceWithReleases(List<Object?> releases) {
  final client = _FakeHttpClient((url) {
    if (url.toString() == UpdateService.releasesApi) {
      return _FakeHttpClientResponse(
        statusCode: HttpStatus.ok,
        body: jsonEncode(releases),
      );
    }
    if (url.toString() == _checksumUrl) {
      return _FakeHttpClientResponse(
        statusCode: HttpStatus.ok,
        body: '$_sha256  $_installerName\n',
      );
    }
    return _FakeHttpClientResponse(statusCode: HttpStatus.notFound, body: '');
  });
  return UpdateService(client: client);
}

void main() {
  test('مقارنة الإصدارات تفرّق الأحدث من الأقدم', () {
    expect(compareVersions('1.0.2', '1.0.1'), greaterThan(0));
    expect(compareVersions('1.0.1', '1.0.2'), lessThan(0));
    expect(compareVersions('1.0.2', '1.0.2'), 0);
    expect(compareVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(compareVersions('2.0.0', '1.99.99'), greaterThan(0));
    expect(compareVersions('1.0', '1.0.0'), 0);
    expect(compareVersions('1.0.3', '1.0.2'), greaterThan(0));
  });

  test('اسم المثبّت المتوقع هو الاسم المنقّط المنشور على GitHub', () {
    expect(
      UpdateService.installerFileName,
      'PlayHub.Manager.-.Mini.Max.AI.exe',
    );
    expect(
      UpdateService.releasesApi,
      'https://api.github.com/repos/mohamed5946/playhub-manager-ai3/releases',
    );
  });

  test('قائمة إصدارات فارغة تعني لا يوجد إصدار منشور', () async {
    final service = _serviceWithReleases(<Object?>[]);
    final result = await service.checkForUpdate(currentVersion: '1.0.5');

    expect(result.status, UpdateCheckStatus.noAsset);
    expect(result.message, 'لا يوجد إصدار منشور');
    expect(result.info, isNull);
  });

  test('أول إصدار تجريبي في القائمة مع المثبّت المنقّط والبصمة يُتاح', () async {
    final service = _serviceWithReleases(<Object?>[
      _release(prerelease: true),
      _release(tag: 'v1.0.5', prerelease: false),
    ]);
    final result = await service.checkForUpdate(currentVersion: '1.0.5');

    expect(result.status, UpdateCheckStatus.updateAvailable);
    expect(result.info, isNotNull);
    expect(result.info!.version, '1.0.6');
    expect(result.info!.downloadUrl, _installerUrl);
    expect(result.info!.sha256, _sha256);
    expect(result.info!.sizeBytes, 123456);
    expect(result.info!.releaseName, 'PlayHub Manager v1.0.6');
  });

  test('إصدار تجريبي أحدث من الحالي لا يُعتبر محدَّثًا إن كان أقدم', () async {
    final service = _serviceWithReleases(<Object?>[
      _release(tag: 'v1.0.6', prerelease: true),
    ]);
    final result = await service.checkForUpdate(currentVersion: '1.0.6');

    expect(result.status, UpdateCheckStatus.upToDate);
    expect(result.info, isNotNull);
    expect(result.info!.version, '1.0.6');
  });

  test('قائمة بلا ملف مثبّت تعني لا يوجد ملف', () async {
    final service = _serviceWithReleases(<Object?>[
      _release(withInstaller: false),
    ]);
    final result = await service.checkForUpdate(currentVersion: '1.0.5');

    expect(result.status, UpdateCheckStatus.noAsset);
    expect(result.message, 'الإصدار المنشور بلا ملف مثبّت');
    expect(result.info, isNull);
  });

  test('مثبّت بلا ملف تحقق (SHA-256) لا يُحدَّث', () async {
    final service = _serviceWithReleases(<Object?>[
      _release(withChecksum: false),
    ]);
    final result = await service.checkForUpdate(currentVersion: '1.0.5');

    expect(result.status, UpdateCheckStatus.noAsset);
    expect(result.message, contains('SHA-256'));
    expect(result.info, isNull);
  });
}
