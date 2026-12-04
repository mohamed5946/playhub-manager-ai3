import 'dart:ui';

import 'package:flutter/material.dart';

/// قوة التمويه الموحّدة لكل النوافذ المنبثقة — مثل برنامج PC Management.
const double _blurSigma = 10;

/// يعرض حوارًا فوق خلفية مموّهة، بعرض أقصى 560px ومحتوى قابل للتمرير
/// داخل الحوار نفسه.
///
/// التمويه يغطي الشاشة كلها: طبقة `BackdropFilter` بملء الشاشة تحت
/// الحوار، فيبقى الحوار حادًا والخلفية مموّهة. `barrierDismissible`
/// يبقى كما هو (نافذة أول دخول مثلًا لا تُغلق بالنقر خارجها).
Future<T?> showBlurredDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  double maxWidth = 560,
  Color? barrierColor,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: barrierColor ?? Colors.black.withOpacity(0.45),
    builder: (context) => Stack(
      children: <Widget>[
        Positioned.fill(
          // طبقة بصرية فقط — لا تستقبل اللمس أبدًا، فيصل النقر خارج
          // الحوار إلى الحاجز ويغلقه (بدونها يبتلع BackdropFilter النقرة
          // على ويندوز الحقيقي فلا يُغلق الحوار بالنقر خارجه).
          child: IgnorePointer(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: _blurSigma, sigmaY: _blurSigma),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: builder(context),
          ),
        ),
      ],
    ),
  );
}

/// يعرض ورقة سفلية فوق خلفية مموّهة — نفس فكرة [showBlurredDialog]
/// لكن بمحتوى يلتصق بأسفل الشاشة.
///
/// الطبقة المموّهة بملء الشاشة داخل الورقة نفسها، فتغطي الخلفية
/// كلها؛ النقر خارج الورقة ما زال يغلقها عبر حاجز المسار، والسحب
/// لأسفل ما زال يعمل كما قبل — لم يتغيّر إلا التمويه والخلفية.
Future<T?> showBlurredBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool barrierDismissible = true,
  bool enableDrag = true,
  Color? backgroundColor,
  ShapeBorder? shape,
  double? elevation,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    isDismissible: barrierDismissible,
    enableDrag: enableDrag,
    backgroundColor: Colors.transparent,
    elevation: 0,
    // عرض المسار كامل الشاشة حتى تغطي طبقة التمويه كل الخلفية؛
    // الورقة نفسها تُقيَّد إلى 640px كما كان الافتراضي قبلًا.
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width,
    ),
    builder: (context) => Stack(
      children: <Widget>[
        Positioned.fill(
          // طبقة بصرية فقط — انظر التعليق في showBlurredDialog.
          child: IgnorePointer(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: _blurSigma, sigmaY: _blurSigma),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Material(
              color: backgroundColor ?? Colors.transparent,
              shape: shape,
              elevation: elevation ?? 16,
              clipBehavior: Clip.antiAlias,
              child: builder(context),
            ),
          ),
        ),
      ],
    ),
  );
}
