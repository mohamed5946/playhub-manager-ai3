import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'anim.dart';
import 'theme.dart';

/// تفاعل لمس/ماوس: تكبير/تصغير ناعم + إضاءة عند المرور
class Pressable extends StatefulWidget {
  final Widget Function(BuildContext, bool hovered) builder;
  final VoidCallback? onTap;
  final double pressedScale;
  const Pressable({super.key, required this.builder, this.onTap, this.pressedScale = .965});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false, _hover = false;
  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? widget.pressedScale : (_hover && enabled ? 1.012 : 1),
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: widget.builder(context, _hover && enabled),
        ),
      ),
    );
  }
}

enum BtnKind { primary, soft, danger, ghost, success }

class PHButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool big;
  final bool expand;
  const PHButton(this.label, {super.key, this.icon, this.onTap, this.kind = BtnKind.primary, this.big = false, this.expand = false});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final h = big ? SP.btnBigH : SP.btnH;
    return Opacity(
      opacity: enabled ? 1 : .4,
      child: Pressable(
        onTap: onTap,
        builder: (ctx, hover) {
          BoxDecoration deco;
          Color fg = C.text;
          switch (kind) {
            case BtnKind.primary:
              // لون موحّد (v1.3.1): التدرّج كان يظهر بلونين على الأزرار العريضة.
              deco = BoxDecoration(
                color: C.primaryDeep,
                borderRadius: BorderRadius.circular(big ? R.m : R.s),
                boxShadow: [BoxShadow(color: C.primary.withOpacity(hover ? .45 : .25), blurRadius: hover ? 26 : 18, offset: const Offset(0, 8))],
              );
              fg = Colors.white;
              break;
            case BtnKind.success:
              // لون موحّد (v1.3.1): التدرّج الأخضر كان يظهر بلونين على الأزرار العريضة.
              deco = BoxDecoration(
                color: C.success,
                borderRadius: BorderRadius.circular(big ? R.m : R.s),
                boxShadow: [BoxShadow(color: C.success.withOpacity(hover ? .4 : .22), blurRadius: 20, offset: const Offset(0, 8))],
              );
              fg = Colors.white;
              break;
            case BtnKind.danger:
              deco = BoxDecoration(
                color: C.danger.withOpacity(hover ? .26 : .16),
                borderRadius: BorderRadius.circular(big ? R.m : R.s),
                border: Border.all(color: C.danger.withOpacity(.5)),
              );
              fg = C.danger;
              break;
            case BtnKind.ghost:
              deco = BoxDecoration(
                borderRadius: BorderRadius.circular(big ? R.m : R.s),
                color: Colors.white.withOpacity(hover ? .07 : 0),
              );
              fg = C.text2;
              break;
            case BtnKind.soft:
              deco = BoxDecoration(
                color: Colors.white.withOpacity(hover ? .12 : .07),
                borderRadius: BorderRadius.circular(big ? R.m : R.s),
                border: Border.all(color: Colors.white.withOpacity(.12)),
              );
              break;
          }
          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: h,
            width: expand ? double.infinity : null,
            decoration: deco,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(big ? R.m : R.s),
              child: Stack(alignment: Alignment.center, children: [
                // لمعة زجاجية علوية خفيفة (v1.3.7) — بيضاء محايدة، لا لون ثانٍ.
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white.withOpacity(.16), Colors.white.withOpacity(0)],
                          stops: const [0.0, 0.55],
                        ),
                      ),
                    ),
                  ),
                ),
                // المحتوى في نص الزرار عموديًا وأفقيًا (إصلاح 18 ديسمبر:
                // كان ملزوقًا فوق لأن الـ Stack بلا توسيط).
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: big ? SP.xxl : SP.xl),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (icon != null) ...[Icon(icon, size: big ? 24 : 20, color: fg), const SizedBox(width: SP.sm)],
                      Flexible(
                        child: Text(label,
                            textAlign: TextAlign.center,
                            style: (big ? T.h3 : T.btn).copyWith(color: fg, height: 1.0)),
                      ),
                    ],
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

class IconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final Color? color;
  const IconBtn(this.icon, {super.key, this.onTap, this.tooltip, this.color});
  @override
  Widget build(BuildContext context) {
    final w = Pressable(
      onTap: onTap,
      builder: (_, hover) => AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(R.s),
          color: Colors.white.withOpacity(hover ? .13 : .07),
          border: Border.all(color: G.edge),
        ),
        child: Icon(icon, size: 20, color: color ?? C.text2),
      ),
    );
    return tooltip == null ? w : Tooltip(message: tooltip!, child: w);
  }
}

class PHField extends StatelessWidget {
  final TextEditingController? controller;
  final String label;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboard;
  final bool number;
  final bool autofocus;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final IconData? icon;
  final String? errorText;
  final List<TextInputFormatter>? formatters;
  final TextDirection? textDirection;
  const PHField({
    super.key,
    this.controller,
    required this.label,
    this.hint,
    this.obscure = false,
    this.keyboard,
    this.number = false,
    this.autofocus = false,
    this.maxLines = 1,
    this.onChanged,
    this.onSubmitted,
    this.icon,
    this.errorText,
    this.formatters,
    this.textDirection,
  });
  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      autofocus: autofocus,
      maxLines: obscure ? 1 : maxLines,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : keyboard,
      inputFormatters: formatters ?? (number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))] : null),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textDirection: textDirection,
      style: T.body,
      cursorColor: C.primary,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: errorText,
        prefixIcon: icon == null ? null : Icon(icon, size: 20, color: C.text3),
      ),
    );
  }
}

/// شارة حالة مضغوطة على قد الكلمة — لا تتمدد بعرض الخلية التي فيها
/// (الـ Row الخارجية تمنع الـ Container من التمدد داخل Expanded).
class StatusPill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const StatusPill(this.text, this.color, {super.key, this.icon});
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: SP.md, vertical: SP.xs),
            decoration: BoxDecoration(
              color: color.withOpacity(.14),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: color.withOpacity(.4)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: SP.xs)],
              Text(text, style: T.tiny.copyWith(color: color, fontWeight: FontWeight.w800)),
            ]),
          ),
        ],
      );
}

/// اسم لا يُقصّ بنقط أبدًا (v1.3.7): يلتفّ على سطر ثانٍ عند الحاجة،
/// والنص الكامل يظهر في تلميح عند المرور — للجداول والقوائم المشتركة.
class NameText extends StatelessWidget {
  final String name;
  final TextStyle? style;
  const NameText(this.name, {super.key, this.style});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: name,
        child: Text(name, style: style ?? T.body, softWrap: true),
      );
}

/// شارة تغيّر ملوّنة حسب المعنى (v1.3.7): السهم للاتجاه واللون للحكم —
/// نزول المصروفات/المرتجعات أخضر، ونزول الإيراد أحمر. انظر [deltaColor].
class DeltaPill extends StatelessWidget {
  final num changePercent;
  final DeltaMeaning meaning;
  final String? suffix;
  const DeltaPill(this.changePercent, {super.key, this.meaning = DeltaMeaning.higherIsGood, this.suffix});
  @override
  Widget build(BuildContext context) {
    final color = deltaColor(changePercent, meaning: meaning);
    final icon = changePercent == 0
        ? Icons.remove_rounded
        : (changePercent > 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded);
    return StatusPill(
      '${changePercent.abs().toStringAsFixed(1)}%${suffix == null ? '' : ' $suffix'}',
      color,
      icon: icon,
    );
  }
}

/// عنوان الصفحة بأسلوب كبير وواضح
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  const PageHeader(this.title, {super.key, this.subtitle, this.actions = const []});
  @override
  Widget build(BuildContext context) {
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: T.h1),
      if (subtitle != null) Padding(padding: const EdgeInsets.only(top: SP.xs), child: Text(subtitle!, style: T.bodyDim)),
    ]);
    return Padding(
      padding: const EdgeInsets.only(bottom: SP.xl),
      child: LayoutBuilder(builder: (context, c) {
        // في العرض الضيق تنزل الإجراءات تحت العنوان بدل ما تفيض يمينًا.
        if (c.maxWidth < 900 && actions.isNotEmpty) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            head,
            const SizedBox(height: SP.lg),
            Wrap(spacing: SP.sm, runSpacing: SP.sm, children: actions),
          ]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: head),
          for (final a in actions) Padding(padding: const EdgeInsetsDirectional.only(start: SP.sm), child: a),
        ]);
      }),
    );
  }
}

class ScreenPad extends StatelessWidget {
  final Widget child;
  const ScreenPad({super.key, required this.child});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(SP.page, SP.xl, SP.page, SP.xl), child: child);
}

/// حالة فاضية موحدة (v1.3.7): أيقونة + عنوان + إرشاد لما يفعله المستخدم
/// + زر إجراء اختياري يقوده للخطوة التالية — لا شاشة فاضية بلا مخرج.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? hint;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState({super.key, required this.icon, required this.title, this.hint, this.actionLabel, this.onAction});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(SP.xxl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [C.primary.withOpacity(.2), Colors.transparent]),
                border: Border.all(color: G.edge),
              ),
              child: Icon(icon, size: 36, color: C.primary),
            ),
            const SizedBox(height: SP.lg),
            Text(title, style: T.h3),
            if (hint != null) Padding(padding: const EdgeInsets.only(top: SP.sm), child: Text(hint!, style: T.small, textAlign: TextAlign.center)),
            if (actionLabel != null && onAction != null)
              Padding(
                padding: const EdgeInsets.only(top: SP.lg),
                child: PHButton(actionLabel!, kind: BtnKind.soft, onTap: onAction),
              ),
          ]),
        ),
      );
}

/// بلاطة إحصائية
class StatTile extends StatelessWidget {
  final String label;
  final Widget value;
  final IconData icon;
  final Color color;
  final String? foot;
  final Widget? footWidget;
  const StatTile({super.key, required this.label, required this.value, required this.icon, this.color = C.primarySoft, this.foot, this.footWidget});
  @override
  Widget build(BuildContext context) => Glass(
        padding: const EdgeInsets.all(SP.card),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 116),
          child: Column(mainAxisSize: MainAxisSize.max, mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: color.withOpacity(.16), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, size: 21, color: color),
            ),
            const SizedBox(width: SP.md),
            Expanded(child: Text(label, style: T.label, softWrap: true)),
          ]),
          const SizedBox(height: SP.lg),
          value,
          if (footWidget != null)
            Padding(padding: const EdgeInsets.only(top: SP.sm), child: footWidget!)
          else if (foot != null)
            Padding(padding: const EdgeInsets.only(top: SP.sm), child: Text(foot!, style: T.tiny)),
          ]),
        ),
      );
}

/// Segmented control
class Seg<V> extends StatelessWidget {
  final List<(V, String)> items;
  final V value;
  final ValueChanged<V> onChanged;
  const Seg({super.key, required this.items, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
            color: Colors.white.withOpacity(.05),
            borderRadius: BorderRadius.circular(R.m),
            border: Border.all(color: C.line)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final it in items)
            Pressable(
              onTap: () => onChanged(it.$1),
              pressedScale: .96,
              builder: (_, __) => AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: SP.lg, vertical: SP.sm),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(R.s),
                  gradient: it.$1 == value ? C.brand : null,
                ),
                child: Text(it.$2,
                    textAlign: TextAlign.center,
                    style: T.btn.copyWith(color: it.$1 == value ? Colors.white : C.text2, height: 1.0)),
              ),
            ),
        ]),
      );
}

/// مفتاح تشغيل/إيقاف (ON/OFF) لإعدادات البرنامج (v1.3.4 — بديل الـ Checkbox).
/// الحالة واضحة من الشكل واللون وحدهما دون نص (v1.3.5): تدرّج العلامة
/// + المقبض يمين = تشغيل، رمادي + المقبض يسار = إيقاف.
/// ملاحظة: لا يوجد مفتاح من هذا النوع في النسخة القديمة (v1.0.6.1 استخدمت
/// Checkbox أيضًا) — هذا المفتاح مبني بلغة تصميم البرنامج الحالية نفسها
/// (زجاج + تدرّج العلامة + خط Cairo) تلبيةً لطلب صريح بإعادته.
class PHToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const PHToggle({super.key, required this.value, this.onChanged});
  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Opacity(
      opacity: enabled ? 1 : .45,
      child: GestureDetector(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: 56,
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: value ? C.brand : null,
            color: value ? null : Colors.white.withOpacity(.07),
            border: Border.all(color: value ? Colors.transparent : C.line),
            boxShadow: value ? [BoxShadow(color: C.primarySoft.withOpacity(.35), blurRadius: 10)] : null,
          ),
          child: Stack(alignment: Alignment.center, children: [
            Align(
              alignment: value ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(.3), blurRadius: 4, offset: const Offset(0, 1))],
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Dropdown بتصميم متناسق — قائمته زجاجية (blur) مثل النوافذ، لا لوحة سادة.
/// القائمة تُرسم في Overlay فوق الحقل مع BackdropFilter عبر `Glass(blur: true)`،
/// فتظهر زجاجية فعلًا مثل نافذة الحوار نفسها (v1.3.2).
/// `compact`: نسخة مضغوطة للجداول — بلا label وبارتفاع 40، فلا تتعدى على
/// الخانة المجاورة.
class PHDropdown<V> extends StatefulWidget {
  final String label;
  final V? value;
  final List<DropdownMenuItem<V>> items;
  final ValueChanged<V?>? onChanged;
  final bool compact;
  const PHDropdown({super.key, required this.label, required this.value, required this.items, this.onChanged, this.compact = false});
  @override
  State<PHDropdown<V>> createState() => _PHDropdownState<V>();
}

class _PHDropdownState<V> extends State<PHDropdown<V>> {
  final _key = GlobalKey();
  OverlayEntry? _entry;
  int _hover = -1;

  Widget? get _selectedChild {
    for (final it in widget.items) {
      if (it.value == widget.value) return it.child;
    }
    return null;
  }

  bool get _open => _entry != null;

  void _toggle() {
    if (widget.onChanged == null) return;
    _open ? _close() : _openMenu();
  }

  void _openMenu() {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final pos = box.localToGlobal(Offset.zero);
    final size = box.size;
    final screenH = MediaQuery.of(context).size.height;
    const itemH = 46.0;
    final menuH = (widget.items.length * itemH + 12).clamp(60.0, 320.0);
    // v1.3.4: القائمة لا تُفتح أبدًا في اتجاه لا يتسع لها — إن لم تتسع
    // تحت الحقل تُفتح لأعلى، وارتفاعها يُقصّ على المساحة المتاحة فعلًا
    // في الاتجاه المختار (مع تمرير داخلي)، فتصل كل الخيارات دائمًا.
    // (قبلها كان «below >= 120» يفتح لأسفل بقائمة 320px في فراغ 120px
    // فتُقطع الخيارات السفلية ولا تصل إليها.)
    final below = screenH - pos.dy - size.height - 10;
    final above = pos.dy - 10;
    final showBelow = below >= menuH || below >= above;
    final avail = showBelow ? below : above;
    final h = menuH <= avail ? menuH : avail.clamp(60.0, menuH);
    final top = showBelow ? pos.dy + size.height + 6 : pos.dy - 6 - h;
    _entry = OverlayEntry(
      builder: (_) => Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _close,
            child: Container(color: Colors.transparent),
          ),
        ),
        Positioned(
          left: pos.dx,
          top: top,
          width: size.width,
          child: Material(
            color: Colors.transparent,
            child: Glass(
              blur: true,
              radius: R.m,
              padding: const EdgeInsets.all(6),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: h),
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (int i = 0; i < widget.items.length; i++)
                      _menuItem(widget.items[i], i),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
    Overlay.of(context).insert(_entry!);
    setState(() {});
  }

  Widget _menuItem(DropdownMenuItem<V> item, int i) {
    final selected = item.value == widget.value;
    final enabled = item.enabled && widget.onChanged != null;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = i),
      onExit: (_) => setState(() => _hover = -1),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                _close();
                item.onTap?.call();
                widget.onChanged?.call(item.value);
              }
            : null,
        child: Opacity(
          opacity: enabled ? 1 : .4,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(R.s),
              color: selected
                  ? C.primary.withOpacity(.14)
                  : (_hover == i ? Colors.white.withOpacity(.07) : Colors.transparent),
              border: selected ? Border.all(color: C.primary.withOpacity(.35)) : null,
            ),
            alignment: AlignmentDirectional.centerStart,
            child: DefaultTextStyle.merge(
              style: T.body.copyWith(color: selected ? C.primary : C.text),
              child: item.child,
            ),
          ),
        ),
      ),
    );
  }

  void _close() {
    _entry?.remove();
    _entry = null;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selectedChild;
    final disabled = widget.onChanged == null;
    final field = widget.compact
        ? IntrinsicWidth(
            // مضغوط على قد المحتوى (v1.3.3): القائمة المنسدلة في الجدول تأخذ
            // عرض نصها + السهم فقط، فلا تدخل على خانة «الحالة» المجاورة.
            child: Container(
              key: _key,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: C.line),
              ),
              child: Row(children: [
                Expanded(
                  child: sel ?? const SizedBox(),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: C.text3),
              ]),
            ),
          )
        : InputDecorator(
            key: _key,
            decoration: InputDecoration(labelText: widget.label),
            isEmpty: sel == null,
            child: Row(children: [
              Expanded(child: sel ?? const SizedBox()),
              const Icon(Icons.keyboard_arrow_down_rounded, color: C.text3),
            ]),
          );
    return Opacity(
      opacity: disabled ? .5 : 1,
      child: MouseRegion(
        cursor: disabled ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: GestureDetector(onTap: _toggle, behavior: HitTestBehavior.opaque, child: field),
      ),
    );
  }
}

// ===== حوارات =====

/// يُسجَّل من AppShell: ما يحدث عند الضغط على الـ toast (فتح نافذة التنبيهات).
void Function(BuildContext context)? onIslandToastTap;

OverlayEntry? _islandEntry;

/// إشعار صغير على شكل جزيرة (Dynamic Island): يطلع من الأسفل وينزل تاني.
/// الضغط عليه يفتح نافذة التنبيهات. يحل محل بانر SnackBar العريض.
void toast(BuildContext context, String msg, {bool error = false}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  _islandEntry?.remove();
  _islandEntry = null;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _IslandToast(
      msg: msg,
      error: error,
      parentContext: context,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (identical(_islandEntry, entry)) _islandEntry = null;
      },
    ),
  );
  _islandEntry = entry;
  overlay.insert(entry);
}

class _IslandToast extends StatefulWidget {
  final String msg;
  final bool error;
  final BuildContext parentContext;
  final VoidCallback onDone;
  const _IslandToast({required this.msg, required this.error, required this.parentContext, required this.onDone});
  @override
  State<_IslandToast> createState() => _IslandToastState();
}

class _IslandToastState extends State<_IslandToast> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: scaledMs(380));
    _c.forward();
    _timer = Timer(Duration(seconds: widget.error ? 4 : 2), _dismiss);
  }

  Future<void> _dismiss() async {
    if (!mounted) return;
    await _c.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 28,
      child: Center(
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 1.6), end: Offset.zero)
              .animate(CurvedAnimation(parent: _c, curve: Curves.easeOutBack)),
          child: FadeTransition(
            opacity: _c,
            child: Material(
              color: Colors.transparent,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () async {
                  _timer?.cancel();
                  await _dismiss();
                  if (widget.parentContext.mounted) onIslandToastTap?.call(widget.parentContext);
                },
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 480),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xF22C2C2E), Color(0xE61C1C1E)],
                    ),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: G.edge),
                    boxShadow: [BoxShadow(color: Colors.black.withOpacity(.5), blurRadius: 24, offset: const Offset(0, 10))],
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(widget.error ? Icons.error_rounded : Icons.check_circle_rounded,
                        color: widget.error ? C.danger : C.success, size: 20),
                    const SizedBox(width: 8),
                    Flexible(child: Text(widget.msg, style: T.body, maxLines: 2, overflow: TextOverflow.ellipsis)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// عرض القائمة الجانبية في AppShell (‏_Sidebar‏) — منطقة المحتوى هي باقي الشاشة.
const double kSidebarWidth = 268;

Future<T?> showGlassDialog<T>(BuildContext context, {required Widget Function(BuildContext) builder}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'close',
    barrierColor: Colors.black.withOpacity(.55),
    transitionDuration: const Duration(milliseconds: 280),
    pageBuilder: (c, _, __) => Directionality(
      textDirection: TextDirection.rtl,
      child: Stack(children: [
        // Blur على منطقة المحتوى فقط (خلف النافذة) — القائمة الجانبية
        // تبقى حادة بلا blur (v1.3.2). التعتيم يغطي الشاشة كلها كالسابق.
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          right: kSidebarWidth,
          child: ClipRect(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(color: Colors.transparent),
            ),
          ),
        ),
        builder(c),
      ]),
    ),
    transitionBuilder: (c, a, _, child) {
      final curved = CurvedAnimation(parent: a, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn);
      return FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: .94, end: 1.0).animate(curved), child: child),
      );
    },
  );
}

class DialogShell extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final double width;
  const DialogShell({super.key, required this.title, this.subtitle, required this.child, this.actions = const [], this.width = 480});
  @override
  Widget build(BuildContext context) => Center(
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width, maxHeight: MediaQuery.of(context).size.height - 60),
            child: Glass(
              blur: true,
              radius: R.xl,
              padding: const EdgeInsets.all(SP.xxl),
              tint: const Color(0xFF1C1C1E),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: T.h2),
                if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitle!, style: T.small)),
                const SizedBox(height: SP.xl),
                Flexible(child: SingleChildScrollView(child: child)),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: SP.xl),
                  // Wrap بدل Row: أزرار كتيرة تلفّ لسطر تانٍ بدل ما تفيض.
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Wrap(spacing: SP.sm, runSpacing: SP.sm, alignment: WrapAlignment.end, children: actions),
                  ),
                ],
              ]),
            ),
          ),
        ),
      );
}

Future<bool> confirmDialog(BuildContext context, String title, String message,
    {String ok = 'تأكيد', bool danger = false}) async {
  final r = await showGlassDialog<bool>(
    context,
    builder: (c) => DialogShell(
      title: title,
      width: 440,
      child: Text(message, style: T.bodyDim),
      actions: [
        PHButton('إلغاء', kind: BtnKind.ghost, onTap: () => Navigator.pop(c, false)),
        PHButton(ok, kind: danger ? BtnKind.danger : BtnKind.primary, onTap: () => Navigator.pop(c, true)),
      ],
    ),
  );
  return r ?? false;
}

/// صف تفاصيل (اسم: قيمة)
class KV extends StatelessWidget {
  final String k;
  final Widget v;
  const KV(this.k, this.v, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: SP.sm),
        child: Row(children: [Expanded(child: Text(k, style: T.bodyDim, softWrap: true)), const SizedBox(width: SP.md), Flexible(child: v)]),
      );
}

/// جدول بسيط أنيق (رأس + صفوف متدرجة الدخول)
class PHTable extends StatelessWidget {
  final List<String> headers;
  final List<List<Widget>> rows;
  final List<double>? flex;
  final String emptyTitle;
  final String emptyHint;
  final String? emptyActionLabel;
  final VoidCallback? onEmptyAction;

  /// ضغط صف كامل (v1.3.7) — مثل فتح ملف العميل من صفه. اختياري.
  final void Function(int index)? onRowTap;
  const PHTable({
    super.key,
    required this.headers,
    required this.rows,
    this.flex,
    this.emptyTitle = 'لا توجد بيانات بعد',
    this.emptyHint = 'ستظهر البيانات هنا فور تسجيل أول حركة',
    this.emptyActionLabel,
    this.onEmptyAction,
    this.onRowTap,
  });
  @override
  Widget build(BuildContext context) {
    final f = flex ?? List.filled(headers.length, 1.0);
    Widget line(List<Widget> cells, {bool head = false, int i = 0}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: SP.lg, vertical: SP.md),
          decoration: BoxDecoration(
            color: head ? Colors.white.withOpacity(.04) : null,
            border: Border(bottom: BorderSide(color: C.line.withOpacity(head ? .16 : .07))),
          ),
          child: Row(children: [
            for (int c = 0; c < cells.length; c++) Expanded(flex: (f[c] * 10).round(), child: cells[c]),
          ]),
        );
    Widget rowWidget(int i) => onRowTap == null
        ? line(rows[i], i: i)
        : MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onRowTap!(i),
              child: line(rows[i], i: i),
            ),
          );
    return Glass(
      padding: EdgeInsets.zero,
      child: Column(children: [
        line([for (final h in headers) Text(h, style: T.tiny, softWrap: true)], head: true),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(SP.xxl),
            child: EmptyState(
              icon: Icons.inbox_rounded,
              title: emptyTitle,
              hint: emptyHint,
              actionLabel: emptyActionLabel,
              onAction: onEmptyAction,
            ),
          )
        else
          for (int i = 0; i < rows.length; i++)
            // الأنيميشن لأول صفوف الشاشة فقط: جدول 200 صف كان يبني
            // 200 TweenAnimationBuilder فيعلّق الصفحة (الأمان والتدقيق).
            if (i < 12)
              Staggered(
                index: i,
                from: const Offset(0, 10),
                child: rowWidget(i),
              )
            else
              rowWidget(i),
      ]),
    );
  }
}
