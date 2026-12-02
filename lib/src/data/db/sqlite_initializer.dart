import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// تهيئة مصنع قواعد البيانات على سطح المكتب (Windows / Linux).
///
/// في الوضع الافتراضي يعمل المصنع في عملية مستقلة (Isolate) فلا يتجمد
/// البرنامج أثناء عمليات القاعدة الطويلة. وفي اختبارات الواجهة يُستخدم
/// الوضع داخل العملية نفسها حتى تُنجز Futures داخل زمن الاختبار.
class SqliteInitializer {
  SqliteInitializer._();

  static bool _initialized = false;

  static void initialize({bool useIsolate = true}) {
    if (_initialized) {
      return;
    }
    sqfliteFfiInit();
    _initialized = true;
    databaseFactory =
        useIsolate ? databaseFactoryFfi : databaseFactoryFfiNoIsolate;
  }
}
