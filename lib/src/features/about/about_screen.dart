import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/gradient_button.dart';

/// صفحة «حول البرنامج» — مفتوحة لكل الموظفين (ليست تبويب إعدادات
/// ولا تُقفل بكلمة مرور المالك): معلومات البرنامج، وكيف تُحفظ
/// البيانات دون إنترنت، وزر اتصال بالمطوّر.
///
/// فتح الرابط: `url_launcher` ليس اعتمادًا في المشروع، فعلى
/// ويندوز يُفتح الرابط في المتصفح الافتراضي عبر `explorer`.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key, this.urlOpener});

  /// رابط صفحة المطوّر.
  static const String developerPortfolioUrl =
      'https://mohamed5946.github.io/portfolio/';

  /// فتح رابط — قابل للحقن في الاختبارات.
  final Future<void> Function(String url)? urlOpener;

  static Future<void> _defaultOpenUrl(String url) async {
    if (Platform.isWindows) {
      await Process.start(
        'explorer',
        <String>[url],
        mode: ProcessStartMode.detached,
      );
    }
  }

  Future<void> _openPortfolio(BuildContext context) async {
    try {
      await (urlOpener ?? _defaultOpenUrl)(developerPortfolioUrl);
    } catch (_) {
      if (context.mounted) {
        showToast(context, 'تعذّر فتح المتصفح',
            type: AppToastType.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppBackground(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: Image.asset(
                      'assets/images/logo.png',
                      width: 148,
                      height: 148,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'PlayHub Manager',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'الإصدار ${AppConstants.appVersion}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'نظام إدارة محلات ألعاب البلايستيشن: الأجهزة والجلسات '
                  'والفواتير والمنتجات والبطولات والتقارير — كلها من جهاز المحل.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 20),
                const GlassCard(
                  padding: EdgeInsets.all(16),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.info_outline,
                          size: 17, color: AppColors.accent),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'كل البيانات محفوظة في ملف SQLite واحد على جهاز المحل، ولا يحتاج البرنامج إنترنت في أي خطوة.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12.5,
                            height: 1.6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GlassCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      const Text(
                        'المطوّر',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          GradientButton(
                            compact: true,
                            onPressed: () => _openPortfolio(context),
                            icon: Icons.open_in_new_outlined,
                            child: const Text('اتصال بالمطور'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Mohamed El Sayed',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
