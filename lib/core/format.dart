import 'package:intl/intl.dart';

final _n0 = NumberFormat('#,##0');
final _n2 = NumberFormat('#,##0.##');

String egp(num v) => '${_n2.format(v)} ج.م';
String num0(num v) => _n0.format(v);
String num2(num v) => _n2.format(v);

String two(int v) => v.toString().padLeft(2, '0');

String fmtClock(int totalSeconds) {
  final s = totalSeconds < 0 ? 0 : totalSeconds;
  return '${two(s ~/ 3600)}:${two((s % 3600) ~/ 60)}:${two(s % 60)}';
}

String fmtMinutes(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (h == 0) return '$m د';
  if (m == 0) return '$h س';
  return '$h س $m د';
}

DateTime dt(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);

/// تنسيق 12 ساعة (v1.3.2): «05:30 م» — لا 24 ساعة في أي مكان يظهر فيه الوقت.
String fmtTime(int ms) {
  final d = dt(ms);
  final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${two(h12)}:${two(d.minute)} ${d.hour < 12 ? 'ص' : 'م'}';
}

String fmtDateTime(int ms) => '${fmtDate(ms)}  ${fmtTime(ms)}';
String fmtDate(int ms) => DateFormat('yyyy/MM/dd').format(dt(ms));

/// ساعة من اليوم (0–23) بصيغة 12 ساعة: «05:00 م».
String fmtHour12(int h) {
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '${two(h12)}:00 ${h < 12 ? 'ص' : 'م'}';
}

/// تسمية مختصرة لمحور الساعات: «12ص»، «5م».
String fmtHour12Short(int h) {
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12${h < 12 ? 'ص' : 'م'}';
}

int startOfDay(DateTime d) => DateTime(d.year, d.month, d.day).millisecondsSinceEpoch;
int endOfDay(DateTime d) => DateTime(d.year, d.month, d.day, 23, 59, 59, 999).millisecondsSinceEpoch;

double toD(Object? v) => v == null ? 0 : (v as num).toDouble();
int toI(Object? v) => v == null ? 0 : (v as num).toInt();
double round2(double v) => (v * 100).roundToDouble() / 100;
