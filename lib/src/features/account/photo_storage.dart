import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// تخزين صور المستخدمين — ملفات بجانب قاعدة البيانات، لا BLOB فيها.
///
/// المسار المخزّن في قاعدة البيانات نسبي دائمًا: `user_photos/<id>.jpg`.
/// ترتيب الكتابة: ملف مؤقت ← تحديث قاعدة البيانات ← نقل مكانه ←
/// حذف القديم. انقطاع بين الخطوات يترك على الأكثر ملفًا مؤقتًا يتيمًا
/// يُنظَّف عند التشغيل؛ قاعدة البيانات لا تشير أبدًا إلى صورة مفقودة.
class PhotoStorage {
  static const String folderName = 'user_photos';

  static String relativePathFor(int userId) => '$folderName/$userId.jpg';

  static Future<Directory> _photosDir() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, folderName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<File> _fileFor(int userId) async {
    final dir = await _photosDir();
    return File(p.join(dir.path, '$userId.jpg'));
  }

  /// يصغّر الصورة إلى 512 بكسل كحد أقصى للضلع الأطول (JPEG بجودة 80)
  /// ويعيد بايتاتها — في الذاكرة فقط، بلا كتابة على القرص.
  /// يرمي StateError برسالة عربية لو تعذّرت قراءة الصورة.
  static Uint8List preparePhoto(List<int> bytes) {
    final decoded = img.decodeImage(Uint8List.fromList(bytes));
    if (decoded == null) {
      throw StateError('تعذّر قراءة الصورة — جرّب صورة أخرى');
    }
    final oriented = img.bakeOrientation(decoded);
    // 512 حد أقصى — الصورة الأصغر تبقى كما هي دون تكبير.
    final resized = oriented.width <= 512 && oriented.height <= 512
        ? oriented
        : oriented.width >= oriented.height
            ? img.copyResize(oriented, width: 512)
            : img.copyResize(oriented, height: 512);
    return Uint8List.fromList(img.encodeJpg(resized, quality: 80));
  }

  /// يصغّر الصورة ويحفظها مكان صورة المستخدم — يعيد المسار النسبي المخزّن.
  static Future<String> savePhoto(int userId, List<int> bytes) async {
    final jpeg = preparePhoto(bytes);
    return writePreparedPhoto(userId, jpeg);
  }

  /// يكتب بايتات صورة مُجهَّزة (من preparePhoto) مكان صورة المستخدم.
  static Future<String> writePreparedPhoto(
      int userId, Uint8List jpeg) async {
    final dir = await _photosDir();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final temp = File(p.join(dir.path, '.tmp-$userId-$stamp.jpg'));
    await temp.writeAsBytes(jpeg, flush: true);
    final target = File(p.join(dir.path, '$userId.jpg'));
    // النقل فوق الملف القديم ذرّي على نفس القرص.
    await temp.rename(target.path);
    return relativePathFor(userId);
  }

  /// يحذف صورة المستخدم إن وُجدت.
  static Future<void> deletePhoto(int userId) async {
    final file = await _fileFor(userId);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// يحذف الملفات المؤقتة اليتيمة من عمليات حفظ انقطعت.
  static Future<void> cleanupOrphans() async {
    try {
      final dir = await _photosDir();
      await for (final entity in dir.list()) {
        final name = p.basename(entity.path);
        if (name.startsWith('.tmp-') && entity is File) {
          await entity.delete();
        }
      }
    } catch (_) {
      // التنظيف أفضل جهد — لا يوقف التشغيل أبدًا.
    }
  }
}
