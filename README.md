# PlayHub Manager v1.2

نظام إدارة محلات PlayStation و Gaming Café — Flutter + Dart + SQLite + Riverpod (Windows Desktop، Local-First، عربي RTL).
مبني وفق وثيقة SRS v1.2: كل المراحل (1 إلى 5 ما عدا الموبايل والفروع المتعددة التي تبقى توسعًا مستقبليًا).

> **مهم — لم يُترجم هذا الكود ولم يُشغَّل بعد.** كُتب في بيئة بدون Flutter SDK وبدون إنترنت، وراجعته بالقراءة وبفحص آلي لتوازن الأقواس والاستيرادات فقط. أول `flutter run` على Windows قد يُظهر أخطاء ترجمة صغيرة؛ أرسلها وتُصلح فورًا.

## التشغيل (Windows)

1. ثبّت Flutter (3.27 أو أحدث) مع Visual Studio "Desktop development with C++".
2. من داخل مجلد المشروع، ولد ملفات منصة Windows (مرة واحدة، لا يمس `lib/`):
   ```
   flutter create --platforms=windows --project-name playhub_manager .
   flutter pub get
   flutter run -d windows
   ```
3. الاختبارات: `flutter test` (اختبارات حساب الأسعار في `test/pricing_test.dart`).
4. لبناء نسخة التسليم: `flutter build windows --release`.

`sqflite_common_ffi` يحتاج `sqlite3.dll` على Windows؛ إن ظهر خطأ تحميل القاعدة أضف `sqlite3_flutter_libs` إلى `pubspec.yaml` أو ضع `sqlite3.dll` بجوار الـ exe.

## الخط (لمظهر أفخم)
التصميم يستخدم Segoe UI/Tahoma افتراضيًا. للحصول على أجمل مظهر عربي: ضع خط **Cairo** (أو IBM Plex Sans Arabic) في `assets/fonts/`، فعّل قسم `fonts` المعلّق في `pubspec.yaml`، وغيّر `kFontFamily` في `lib/core/theme.dart`.

## أول تشغيل
1. شاشة إعداد لمرة واحدة: باسورد الأدمن (مرتين) ← عدد الـ Partitions (الافتراضي 4) ← اسم المحل وسعر الساعة الفردي.
2. يُنشأ حساب دخول يومي للمالك باسم `admin` بنفس الباسورد (قابل لإعادة التعيين من الموظفون).
3. الإعدادات (للأدمن فقط) تطلب باسورد الأدمن كل مرة وتُقفل عند الخروج منها أو بعد خمول.
4. افتح وردية من شاشة الورديات قبل تسجيل أي دفع.

## البنية
```
lib/
  core/       theme (Design System) · widgets · anim · format · permissions
  data/       database (schema) · settings · audit/diag logs
  services/   pricing · auth · backup · export · break-even
  repos/      partitions · sessions/invoices · shifts · products · customers · tournaments · maintenance · reports
  features/   auth · shell · dashboard · stations · invoices · cashbox · customers · inventory
              maintenance · tournaments · reports · settings · employees · backup · customer_display
```
قاعدة البيانات: `%APPDATA%\...\PlayHub\playhub.db` (SQLite واحدة). النسخ الاحتياطية في Documents\PlayHub\Backups أو المسار الذي يحدده الأدمن.

## قرارات وتفسيرات عليك مراجعتها
- **PDF**: التصدير يولّد صفحة HTML مصمّمة للطباعة (RTL) تُفتح في المتصفح ومنها «حفظ كـ PDF»؛ لأن مكتبات PDF لا تشكّل الحروف العربية بشكل موثوق. CSV يُصدَّر بـ UTF-8 مع BOM ليفتح سليمًا في Excel.
- **شاشة العميل**: تعمل داخل نافذة البرنامج بوضع «ملء الشاشة». نافذة ثانية حقيقية على شاشة منفصلة تحتاج حزمة multi-window وتُضاف لاحقًا.
- **بيع المنتجات المباشر** (عميل عابر بدون جلسة) يُسجَّل بجلسة داخلية مسوّاة من النوع `direct` وتُستثنى من تقارير الإشغال.
- **الدراعات**: لها سجل وتذاكر وحالة (المعطّل لا يُخصّص) لكن لا تُختار داخل نافذة بدء الجلسة بعد.
- **الأرقام المالية** مخزّنة بالجنيه كأعداد عشرية مقرّبة لخانتين.
- الحد الأدنى لكلمة المرور 4 أحرف (`kMinPasswordLength` في `auth_service.dart`).
- الدفع من الرصيد وبيع الباقات وشحن الرصيد تتطلب وردية مفتوحة.

## الأمان
كلمات المرور وباسورد الأدمن: SHA-256 مع Salt عشوائي و5000 تكرار، ولا تُكتب في أي سجل. سجل التدقيق يسجّل الأسعار والخصومات والاستردادات والإعدادات والأجهزة والدخول الفاشل للإعدادات.
