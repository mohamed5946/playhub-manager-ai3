/// صياغة المدد الزمنية للعرض على الشاشات.
class DurationText {
  DurationText._();

  /// 01:23:45 — يُستخدم في العدّاد الحي.
  static String clock(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(hours)}:${two(minutes)}:${two(seconds)}';
  }

  /// 1 س 25 د — صيغة مختصرة للفاتورة.
  static String short(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    if (hours > 0 && minutes > 0) {
      return '$hours س $minutes د';
    }
    if (hours > 0) {
      return '$hours س';
    }
    return '$minutes د';
  }

  /// المدة بالدقائق وهي الأساس في حساب الفاتورة.
  static double toMinutes(Duration duration) =>
      duration.inMilliseconds / 60000.0;
}
