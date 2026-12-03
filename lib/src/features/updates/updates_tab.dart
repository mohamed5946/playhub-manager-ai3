import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/app_colors.dart';
import '../../core/app_constants.dart';
import '../../core/widgets/glass_card.dart';
import 'update_service.dart';

/// تبويب التحديثات داخل الإعدادات — يفحص GitHub Releases
/// لإصدار أحدث، وينزّل المثبّت ويشغّله من داخل البرنامج.
class UpdatesTab extends StatefulWidget {
  const UpdatesTab({super.key});

  @override
  State<UpdatesTab> createState() => _UpdatesTabState();
}

class _UpdatesTabState extends State<UpdatesTab> {
  final UpdateService _service = UpdateService();
  UpdateInfo? _latest;
  String? _status;
  String? _error;
  bool _checking = false;
  bool _downloading = false;
  double _progress = 0;

  bool get _hasUpdate =>
      _latest != null &&
      compareVersions(_latest!.version, AppConstants.appVersion) > 0;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
      _status = null;
    });
    try {
      final latest = await _service.checkForUpdate();
      if (!mounted) {
        return;
      }
      setState(() {
        _latest = latest;
        _status = latest == null
            ? 'تعذّر الوصول إلى خوادم التحديث — تحقق من الإنترنت وحاول مجددًا.'
            : compareVersions(latest.version, AppConstants.appVersion) > 0
                ? 'يوجد إصدار أحدث: ${latest.version}'
                : 'أنت على أحدث إصدار.';
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'تعذّر فحص التحديث: $error');
      }
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
  }

  Future<void> _downloadAndInstall() async {
    final latest = _latest;
    if (latest == null) {
      return;
    }
    setState(() {
      _downloading = true;
      _error = null;
      _progress = 0;
    });
    try {
      await _service.downloadAndLaunch(
        latest,
        onProgress: (received, total) {
          if (mounted && total > 0) {
            setState(() => _progress = received / total);
          }
        },
      );
      if (mounted) {
        setState(() {
          _status = 'بدأ المثبّت — سيُغلق البرنامج الآن لإتمام التحديث.';
        });
      }
      // إغلاق البرنامج حتى يتمكن المثبّت من استبدال ملفاته.
      await Future<void>.delayed(const Duration(seconds: 1));
      exit(0);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'تعذّر تنزيل التحديث: $error';
          _downloading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          GlassCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.system_update_alt,
                        size: 22,
                        color: AppColors.primaryLight,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          const Text(
                            'تحديثات البرنامج',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'الإصدار الحالي: ${AppConstants.appVersion}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_status != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (_hasUpdate
                              ? AppColors.warning
                              : AppColors.success)
                          .withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _status!,
                      style: TextStyle(
                        color: _hasUpdate
                            ? AppColors.warning
                            : AppColors.success,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (_downloading) ...<Widget>[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(value: _progress),
                  const SizedBox(height: 6),
                  Text(
                    'جاري التنزيل... ${(_progress * 100).toStringAsFixed(0)}٪',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    FilledButton.icon(
                      onPressed: _checking || _downloading ? null : _check,
                      icon: _checking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh, size: 18),
                      label: const Text('فحص التحديثات'),
                    ),
                    const SizedBox(width: 10),
                    if (_hasUpdate)
                      FilledButton.icon(
                        onPressed:
                            _downloading ? null : _downloadAndInstall,
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: Text('حدّث إلى ${_latest!.version}'),
                      ),
                  ],
                ),
                if (_latest != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    'آخر إصدار منشور: ${_latest!.releaseName} — '
                    'نُشر في ${_latest!.publishedAt.day}/${_latest!.publishedAt.month}/${_latest!.publishedAt.year}',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'التحديث ينزّل المثبّت الرسمي من GitHub ويشغّله، ثم يغلق البرنامج '
            'حتى يكتمل التثبيت. بياناتك محفوظة محليًا ولا يمسّها التحديث.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
