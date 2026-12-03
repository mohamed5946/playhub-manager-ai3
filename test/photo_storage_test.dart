import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:playhub_manager/src/features/account/photo_storage.dart';

void main() {
  Uint8List sampleJpeg({int width = 800, int height = 600}) {
    final image = img.Image(width: width, height: height);
    img.fill(image, color: img.ColorRgb8(30, 60, 120));
    return Uint8List.fromList(img.encodeJpg(image));
  }

  test('الصورة الكبيرة تُصغَّر إلى 512 بكسل كحد أقصى', () {
    final jpeg = PhotoStorage.preparePhoto(sampleJpeg());
    final decoded = img.decodeImage(jpeg)!;
    expect(decoded.width, lessThanOrEqualTo(512));
    expect(decoded.height, lessThanOrEqualTo(512));
    expect(decoded.width, 512);
  });

  test('الصورة الصغيرة تبقى كما هي دون تكبير', () {
    final jpeg = PhotoStorage.preparePhoto(sampleJpeg(width: 200, height: 150));
    final decoded = img.decodeImage(jpeg)!;
    expect(decoded.width, 200);
    expect(decoded.height, 150);
  });

  test('بايتات ليست صورة ترفض برسالة عربية', () {
    expect(
      () => PhotoStorage.preparePhoto(
        Uint8List.fromList('ليست صورة'.codeUnits),
      ),
      throwsStateError,
    );
  });

  test('المسار النسبي ثابت لكل مستخدم', () {
    expect(PhotoStorage.relativePathFor(7), 'user_photos/7.jpg');
    expect(PhotoStorage.folderName, 'user_photos');
  });
}
