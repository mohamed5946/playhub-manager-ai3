import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// مقبض فيديو مقدمة الدخول — فصل قابل للاختبار.
///
/// الإنتاج يستخدم `RealLoginIntroHandle` (الفيديو الحقيقي عبر
/// video_player — على ويندوز يقدّمه video_player_win عبر Media
/// Foundation). الاختبارات تحقن مقبضًا مزيفًا فلا يُشغَّل فيديو
/// حقيقي داخل `flutter test` أبدًا.
abstract class LoginIntroHandle {
  /// اكتملت التهيئة والفيديو جاهز للعرض.
  bool get isReady;

  /// يُستدعى مرة واحدة حين يصل الفيديو إلى إطاره الأخير.
  VoidCallback? onFinished;

  /// تهيئة الفيديو (بلا صوت، بلا تكرار). ترجع false أو ترمي
  /// عند أي فشل — حينها تعرض شاشة الدخول الصورة الثابتة.
  Future<bool> initialize();

  /// تشغيل مرة واحدة من البداية.
  Future<void> play();

  /// عرض الفيديو بملء الشاشة (قصّ لتغطية المساحة).
  Widget buildView();

  /// إيقاف الفيديو وتحرير موارده.
  Future<void> dispose();
}

/// الفيديو الحقيقي: `assets/videos/login_intro.mp4` — مرة واحدة،
/// صامت، بلا تكرار؛ عند انتهائه يبقى الإطار الأخير ظاهرًا.
class RealLoginIntroHandle implements LoginIntroHandle {
  RealLoginIntroHandle()
      : _controller =
            VideoPlayerController.asset('assets/videos/login_intro.mp4');

  final VideoPlayerController _controller;
  bool _finishedNotified = false;

  @override
  VoidCallback? onFinished;

  @override
  bool get isReady => _controller.value.isInitialized;

  @override
  Future<bool> initialize() async {
    _controller.addListener(_checkFinished);
    await _controller.initialize();
    await _controller.setLooping(false);
    await _controller.setVolume(0);
    return _controller.value.isInitialized;
  }

  void _checkFinished() {
    final value = _controller.value;
    if (_finishedNotified ||
        !value.isInitialized ||
        value.duration == Duration.zero) {
      return;
    }
    if (value.position >= value.duration) {
      _finishedNotified = true;
      onFinished?.call();
    }
  }

  @override
  Future<void> play() => _controller.play();

  @override
  Widget buildView() {
    // الفيديو 1280×720؛ الـ FittedBox يقصّ ليغطي الشاشة كاملة.
    return SizedBox.expand(
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: 1280,
          height: 720,
          child: VideoPlayer(_controller),
        ),
      ),
    );
  }

  @override
  Future<void> dispose() async {
    _controller.removeListener(_checkFinished);
    await _controller.dispose();
  }
}
