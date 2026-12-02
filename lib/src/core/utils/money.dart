import 'package:intl/intl.dart';

/// كل المبالغ داخل البرنامج تُحفظ وتُحسب بالأقروش (أعداد صحيحة).
///
/// الجنيه المصري = 100 قرش، والتقريب يكون دائمًا لفوق.
/// الأعداد العشرية تظهر في العرض فقط — لا تُخزَّن ولا يُحسَب بها.
class Money {
  Money._();

  static const String symbol = 'ج.م';

  /// عدد الأقروش في الجنيه المصري الواحد.
  static const int piastersPerPound = 100;

  static final NumberFormat _withDecimals = NumberFormat('#,##0.00', 'en_US');
  static final NumberFormat _whole = NumberFormat('#,##0', 'en_US');

  /// 12550 قروش ← "125.50 ج.م"
  static String format(int piasters) =>
      '${_withDecimals.format(toEgp(piasters))} $symbol';

  /// 12550 قروش ← "126 ج.م" — للبطاقات الضيقة.
  static String formatWhole(int piasters) =>
      '${_whole.format(toEgp(piasters).round())} $symbol';

  /// 12550 قروش ← "125.50" بلا رمز العملة.
  static String number(int piasters) => _withDecimals.format(toEgp(piasters));

  /// الأقروش ← جنيه كعدد عشري — للعرض فقط.
  static double toEgp(int piasters) => piasters / piastersPerPound;

  /// نص بالجنيه ← أقروش، بتقريب لفوق (5.455 ج.م ← 546 قرش).
  static int parsePiasters(String text) {
    final cleaned =
        text.replaceAll(RegExp(r'[^0-9.,]'), '').replaceAll(',', '.').trim();
    if (cleaned.isEmpty) {
      return 0;
    }
    final parts = cleaned.split('.');
    final whole = int.tryParse(parts[0]) ?? 0;
    var fraction = 0;
    if (parts.length > 1 && parts[1].isNotEmpty) {
      final digits = parts[1].padRight(3, '0').substring(0, 3);
      final thousandths = int.tryParse(digits) ?? 0;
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
