import 'package:flutter/material.dart';

/// منتقي تاريخ بأرقام غربية (0-9) دائمًا، حتى مع لغة التطبيق العربية.
///
/// لغة التطبيق `ar_EG` تجعل `showDatePicker` الافتراضي يعرض الأرقام
/// الشرقية (١٢٣)؛ تمرير `en_US` هنا يثبّت الأرقام الغربية مع إبقاء
/// التسميات عربية.
Future<DateTime?> showWesternDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  return showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    locale: const Locale('en', 'US'),
    helpText: 'اختر يوم',
    cancelText: 'إلغاء',
    confirmText: 'حسنًا',
  );
}
