import 'package:intl/intl.dart';

/// كل المبالغ داخل البرنامج تُحفظ وتُحسَب بالأقروش (أعداد صحيحة).
///
/// الجنيه المصري = 100 قرش، والتقريب يكون دائمًا لفوق.
/// الأعداد العشرية تظهر في العرض فقط — لا تُخزَّن ولا يُحسَب بها.
class Money {
  Money._();

  static const String symbol = 'EGP';

  /// عدد الأقروش في الجنيه المصري الواحد.
  static const int piastersPerPound = 100;

  static final NumberFormat _withDecimals = NumberFormat('#,##0.00', 'en_US');
  static final NumberFormat _whole = NumberFormat('#,##0', 'en_US');

  /// 12550 قروش ← "125.50 EGP"
  static String format(int piasters) =>
      '${_withDecimals.format(toEgp(piasters))} $symbol';

  /// 12550 قروش ← "126 EGP" — للبطاقات الضيقة.
  static String formatWhole(int piasters) =>
      '${_whole.format(toEgp(piasters).round())} $symbol';

  /// 12550 قروش ← "125.50" بلا رمز العملة.
  static String number(int piasters) => _withDecimals.format(toEgp(piasters));

  /// الأقروش ← جنيه كعدد عشري — للعرض فقط.
  static double toEgp(int piasters) => piasters / piastersPerPound;

  static const Map<String, String> _easternDigits = <String, String>{
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
    '۰': '0',
    '۱': '1',
    '۲': '2',
    '۳': '3',
    '۴': '4',
    '۵': '5',
    '۶': '6',
    '۷': '7',
    '۸': '8',
    '۹': '9',
  };

  /// نص بالجنيه ← أقروش، بتقريب لفوق (5.455 EGP ← 546 قرش).
  ///
  /// القيمة الفارغة أو غير الصالحة تعيد null بدل رقم مخترَع — على المتصل
  /// أن يعرض خطأ تحقق. الفواصل الألفية (1,000) تُقرأ ألفًا كاملة،
  /// والأرقام العربية المشرقية (١٢٣) تُقرأ كما هي، والسالب مرفوض
  /// (لا يُقلب موجبًا أبدًا).
  static int? parsePiasters(String text) {
    var cleaned = text.trim();
    if (cleaned.isEmpty) {
      return null;
    }
    // الأرقام المشرقية ← غربية.
    _easternDigits.forEach((eastern, western) {
      cleaned = cleaned.replaceAll(eastern, western);
    });
    // السالب — أيًا كان موضعه — غير صالح لمبالغ الإدخال.
    if (cleaned.contains('-') || cleaned.contains('−')) {
      return null;
    }
    // الفاصلة العشرية العربية (٫) ← نقطة.
    cleaned = cleaned.replaceAll('٫', '.');
    // فواصل المسافات والشرطة السفلية وفاصل الألوف العربي تُحذف.
    cleaned = cleaned
        .replaceAll(' ', '')
        .replaceAll('_', '')
        .replaceAll('٬', '')
        .replaceAll(' ', '');
    if (cleaned.isEmpty) {
      return null;
    }
    // حرف واحد غير الأرقام والنقطة والفاصلة ⇒ غير صالح.
    if (RegExp(r'[^0-9.,]').hasMatch(cleaned)) {
      return null;
    }
    final hasDot = cleaned.contains('.');
    final hasComma = cleaned.contains(',');
    if (hasDot && hasComma) {
      // الاثنان معًا: الفاصلة ألفية والنقطة عشرية (1,000.50).
      cleaned = cleaned.replaceAll(',', '');
    } else if (hasComma) {
      final commaCount = ','.allMatches(cleaned).length;
      if (commaCount > 1) {
        // 1,000,000 — كل الفواصل ألفية.
        cleaned = cleaned.replaceAll(',', '');
      } else {
        final after = cleaned.split(',').last;
        if (after.length == 3) {
          // 1,000 — فاصلة ألفية.
          cleaned = cleaned.replaceAll(',', '');
        } else {
          // 1,5 — فاصلة عشرية.
          cleaned = cleaned.replaceAll(',', '.');
        }
      }
    }
    if ('.'.allMatches(cleaned).length > 1) {
      return null;
    }
    final parts = cleaned.split('.');
    final whole = int.tryParse(parts[0].isEmpty ? '0' : parts[0]);
    if (whole == null) {
      return null;
    }
    var fraction = 0;
    if (parts.length > 1 && parts[1].isNotEmpty) {
      final digits = parts[1].padRight(3, '0').substring(0, 3);
      final thousandths = int.tryParse(digits);
      if (thousandths == null) {
        return null;
      }
      // كل 10 من الأجزاء = قرش واحد، والحد الأخير يُقرَّب لفوق.
      fraction = (thousandths / 10).ceil();
    }
    return whole * piastersPerPound + fraction;
  }

  /// قسمة بتقريب لفوق — لا تُنتج كسورًا عشرية أبدًا.
  static int ceilDiv(int numerator, int denominator) {
    if (denominator == 0 || numerator <= 0) {
      return 0;
    }
    return (numerator + denominator - 1) ~/ denominator;
  }

  /// ضرب بعدد صحيح في معامل عشري مع تقريب لفوق.
  static int ceilMul(int value, double factor) => (value * factor).ceil();

  /// جمع آمن لا ينزل تحت الصفر.
  static int clampAtZero(int value) => value < 0 ? 0 : value;
}
