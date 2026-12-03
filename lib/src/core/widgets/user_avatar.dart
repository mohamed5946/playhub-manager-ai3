import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_colors.dart';

/// صورة المستخدم داخل دائرة — ملف الصورة إن وُجد، وإلا الحرف الأول
/// من الاسم، وإلا علامة استفهام. القاعدة مكتوبة مرة واحدة هنا
/// وتُستخدم في بطاقة الترحيب والشريط العلوي وصفحة الحساب وصفوف المراجعة.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    this.photoPath,
    this.displayName,
    this.radius = 21,
    this.fontSize,
  });

  final String? photoPath;
  final String? displayName;
  final double radius;
  final double? fontSize;

  @override
  Widget build(BuildContext context) {
    final path = photoPath;
    if (path != null && path.isNotEmpty) {
      return _PhotoAvatar(photoPath: path, radius: radius);
    }
    final name = (displayName ?? '').trim();
    final initial = name.isEmpty ? '؟' : name.characters.first;
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primary.withOpacity(0.2),
      child: Text(
        initial,
        style: TextStyle(
          color: AppColors.accent,
          fontSize: fontSize ?? radius * 0.85,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _PhotoAvatar extends StatefulWidget {
  const _PhotoAvatar({required this.photoPath, required this.radius});

  final String photoPath;
  final double radius;

  @override
  State<_PhotoAvatar> createState() => _PhotoAvatarState();
}

class _PhotoAvatarState extends State<_PhotoAvatar> {
  late final Future<File?> _fileFuture;

  @override
  void initState() {
    super.initState();
    _fileFuture = getApplicationSupportDirectory().then((dir) async {
      final file = File(p.join(dir.path, widget.photoPath));
      return await file.exists() ? file : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: _fileFuture,
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) {
          return CircleAvatar(
            radius: widget.radius,
            backgroundColor: AppColors.primary.withOpacity(0.2),
            child: Text(
              '؟',
              style: TextStyle(
                color: AppColors.accent,
                fontSize: widget.radius * 0.85,
                fontWeight: FontWeight.w800,
              ),
            ),
          );
        }
        return CircleAvatar(
          radius: widget.radius,
          backgroundColor: AppColors.surface,
          backgroundImage: FileImage(file),
          onBackgroundImageError: (_, __) {},
        );
      },
    );
  }
}
