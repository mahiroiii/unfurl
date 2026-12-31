import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../look/icon.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/type.dart';
import '../native.dart';

/// Gives under the finger and springs back.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.onTapAt,
    this.label,
    this.selected,
    this.depth = 0.05,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Like [onTap], with the point touched, in screen coordinates.
  final void Function(Offset point)? onTapAt;

  /// Read out by screen readers.
  final String? label;
  final bool? selected;

  /// How far it gives.
  final double depth;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  late final _press = AnimationController.unbounded(vsync: this, value: 0);
  Offset _point = Offset.zero;

  bool get _enabled => widget.onTap != null || widget.onTapAt != null;

  void _tap() {
    widget.onTap?.call();
    widget.onTapAt?.call(_point);
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    enabled: _enabled,
    selected: widget.selected,
    label: widget.label,
    // A label says it all; what is drawn inside would only repeat it.
    excludeSemantics: widget.label != null,
    onTap: widget.label == null || !_enabled ? null : _tap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: !_enabled
          ? null
          : (details) {
              _point = details.globalPosition;
              _press.spring(1, Springs.snappy);
            },
      onTapUp: !_enabled ? null : (_) => _press.spring(0, Springs.bouncy),
      onTapCancel: !_enabled ? null : () => _press.spring(0, Springs.bouncy),
      onTap: !_enabled ? null : _tap,
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              Native.instance.haptic('long');
              _press.spring(0, Springs.bouncy);
              widget.onLongPress!();
            },
      child: AnimatedBuilder(
        animation: _press,
        builder: (context, child) =>
            Transform.scale(scale: 1 - widget.depth * _press.value, child: child),
        child: widget.child,
      ),
    ),
  );
}

enum ButtonKind { primary, accent, plain, danger, quietDanger }

/// The pill-shaped button.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.text,
    required this.onTap,
    this.icon,
    this.kind = ButtonKind.primary,
    this.height = 50,
    this.expand = false,
  });

  final String text;
  final VoidCallback? onTap;
  final Glyph? icon;
  final ButtonKind kind;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final (fill, ink) = switch (kind) {
      ButtonKind.primary => (palette.primary, palette.onPrimary),
      ButtonKind.accent => (palette.accent, palette.onAccent),
      ButtonKind.plain => (palette.fill2, palette.text),
      ButtonKind.danger => (palette.danger, const Color(0xFFFFFFFF)),
      ButtonKind.quietDanger => (palette.fill2, palette.danger),
    };
    return Pressable(
      onTap: onTap,
      depth: 0.035,
      child: AnimatedOpacity(
        opacity: onTap == null ? 0.4 : 1,
        duration: const Duration(milliseconds: 180),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          height: height,
          padding: EdgeInsets.symmetric(horizontal: height * 0.42),
          decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(height / 2)),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                LineIcon(icon!, size: height * 0.37, color: ink),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: height > 44 ? 15.5 : 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A round button holding an icon, on frosted glass unless [bare].
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 44,
    this.iconSize = 20,
    this.filled = false,
    this.bare = false,
    this.color,
    this.drawn,
  });

  final Glyph icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final bool filled;
  final bool bare;
  final Color? color;
  final Animation<double>? drawn;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Pressable(
      onTap: onTap,
      label: label,
      depth: 0.12,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: bare
            ? null
            : BoxDecoration(
                shape: BoxShape.circle,
                color: filled
                    ? palette.primary
                    : palette.dark
                    ? palette.text.withValues(alpha: 0.10)
                    : const Color(0x9EFFFFFF),
                border: filled ? null : Border.all(color: palette.line),
              ),
        child: LineIcon(
          icon,
          size: iconSize,
          drawn: drawn,
          color: color ?? (filled ? palette.onPrimary : palette.text),
        ),
      ),
    );
  }
}

/// A few choices side by side; the thumb springs to the chosen one.
class Segmented<T> extends StatefulWidget {
  const Segmented({super.key, required this.value, required this.options, required this.onChanged});

  final T value;
  final List<(T, String, bool)> options;
  final ValueChanged<T> onChanged;

  @override
  State<Segmented<T>> createState() => _SegmentedState<T>();
}

class _SegmentedState<T> extends State<Segmented<T>> with SingleTickerProviderStateMixin {
  int get _index => max(0, widget.options.indexWhere((option) => option.$1 == widget.value));
  late final _at = AnimationController.unbounded(vsync: this, value: _index.toDouble());

  @override
  void didUpdateWidget(Segmented<T> old) {
    super.didUpdateWidget(old);
    _at.spring(_index.toDouble(), Springs.snappy);
  }

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final count = widget.options.length;
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: palette.fill, borderRadius: BorderRadius.circular(14)),
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth / count;
          return Stack(
            children: [
              AnimatedBuilder(
                animation: _at,
                builder: (context, child) {
                  // Stretches a little while it travels.
                  final stretch = min(10.0, _at.velocity.abs() * 1.1);
                  return Positioned(
                    left: width * _at.value - stretch / 2,
                    width: width + stretch,
                    top: 0,
                    bottom: 0,
                    child: child!,
                  );
                },
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.raised,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: const [
                      BoxShadow(color: Color(0x24000000), blurRadius: 5, offset: Offset(0, 1.5)),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final (value, text, enabled) in widget.options)
                    Expanded(
                      child: Semantics(
                        container: true,
                        button: true,
                        selected: value == widget.value,
                        enabled: enabled,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: !enabled || value == widget.value
                              ? null
                              : () {
                                  Native.instance.haptic();
                                  widget.onChanged(value);
                                },
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 200),
                              style: DefaultTextStyle.of(context).style.copyWith(
                                fontSize: 13.5,
                                fontWeight: value == widget.value
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: !enabled
                                    ? palette.text3.withValues(alpha: 0.5)
                                    : value == widget.value
                                    ? palette.text
                                    : palette.text2,
                              ),
                              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A row with a switch.
class SwitchRow extends StatefulWidget {
  const SwitchRow({
    super.key,
    required this.text,
    required this.value,
    required this.onChanged,
    this.hint,
  });

  final String text;
  final String? hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  State<SwitchRow> createState() => _SwitchRowState();
}

class _SwitchRowState extends State<SwitchRow> with SingleTickerProviderStateMixin {
  late final _at = AnimationController.unbounded(vsync: this, value: widget.value ? 1 : 0);

  @override
  void didUpdateWidget(SwitchRow old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _at.spring(widget.value ? 1 : 0, Springs.snappy);
  }

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      container: true,
      toggled: widget.value,
      label: widget.text,
      excludeSemantics: true,
      onTap: () => widget.onChanged(!widget.value),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          Native.instance.haptic();
          widget.onChanged(!widget.value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.text, style: const TextStyle(fontWeight: FontWeight.w500)),
                    if (widget.hint case final hint?)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(hint, style: Type.small.copyWith(color: palette.text3)),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              AnimatedBuilder(
                animation: _at,
                builder: (context, _) {
                  final t = _at.value;
                  final on = t.clamp(0.0, 1.0);
                  // The knob widens as it crosses over.
                  final wide = 23.0 + min(9.0, _at.velocity.abs() * 0.9);
                  return Container(
                    width: 50,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color.lerp(palette.fill2, palette.accent, on),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          left: 3.5 + (50 - 7 - wide) * t,
                          top: 3.5,
                          child: Container(
                            width: wide,
                            height: 23,
                            decoration: BoxDecoration(
                              color: Color.lerp(const Color(0xFFFFFFFF), palette.onAccent, on),
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x38000000),
                                  blurRadius: 4,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A slider whose thumb grows while held.
class SliderBar extends StatefulWidget {
  const SliderBar({
    super.key,
    required this.value,
    required this.onChanged,
    this.onChangeEnd,
    this.steps,
    this.label,
  });

  /// From 0 to 1.
  final double value;
  final ValueChanged<double> onChanged;
  final ValueChanged<double>? onChangeEnd;

  /// Stops along the way, each marked by a tick under the finger.
  final int? steps;
  final String? label;

  @override
  State<SliderBar> createState() => _SliderBarState();
}

class _SliderBarState extends State<SliderBar> with SingleTickerProviderStateMixin {
  late final _hold = AnimationController(vsync: this, duration: const Duration(milliseconds: 180));
  double? _sent;

  static const _inset = 13.0;

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _move(double x, double width) {
    var value = ((x - _inset) / (width - 2 * _inset)).clamp(0.0, 1.0);
    if (widget.steps case final steps?) value = (value * steps).round() / steps;
    if (value == _sent) return;
    if (_sent != null && widget.steps != null) Native.instance.haptic();
    _sent = value;
    widget.onChanged(value);
  }

  void _end() {
    _hold.reverse();
    if (_sent case final value?) widget.onChangeEnd?.call(value);
    _sent = null;
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      container: true,
      slider: true,
      label: widget.label,
      value: '${(widget.value * 100).round()}%',
      child: LayoutBuilder(
        builder: (context, box) => RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            // Claims sideways drags before a list around it can scroll.
            HorizontalDragGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
                  HorizontalDragGestureRecognizer.new,
                  (recognizer) => recognizer
                    ..onDown = ((_) => _hold.forward())
                    ..onStart = ((details) => _move(details.localPosition.dx, box.maxWidth))
                    ..onUpdate = ((details) => _move(details.localPosition.dx, box.maxWidth))
                    ..onEnd = ((_) => _end())
                    ..onCancel = _hold.reverse,
                ),
            TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (recognizer) => recognizer
                ..onTapUp = (details) {
                  _move(details.localPosition.dx, box.maxWidth);
                  _end();
                },
            ),
          },
          child: SizedBox(
            height: 40,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: widget.value.clamp(0.0, 1.0)),
              duration: Duration(milliseconds: _sent == null ? 260 : 60),
              curve: Curves.easeOut,
              builder: (context, value, _) => CustomPaint(
                size: Size(box.maxWidth, 40),
                painter: _SliderPainter(value, _hold, palette),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SliderPainter extends CustomPainter {
  _SliderPainter(this.value, this.hold, this.palette) : super(repaint: hold);

  final double value;
  final Animation<double> hold;
  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = _SliderBarState._inset;
    final y = size.height / 2;
    final x = inset + (size.width - 2 * inset) * value;
    final held = Curves.easeOut.transform(hold.value);
    final thick = 4.0 + 3.0 * held;
    RRect bar(double from, double to) =>
        RRect.fromLTRBR(from, y - thick / 2, to, y + thick / 2, Radius.circular(thick / 2));
    canvas.drawRRect(bar(2, size.width - 2), Paint()..color = palette.fill2);
    canvas.drawRRect(bar(2, x), Paint()..color = palette.accent);
    final radius = 10.0 + 2.5 * held;
    canvas.drawCircle(
      Offset(x, y + 1),
      radius,
      Paint()
        ..color = const Color(0x3D000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(Offset(x, y), radius, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(
      Offset(x, y),
      3.4 + 1.6 * held,
      Paint()..color = palette.accent.withValues(alpha: 0.35 + 0.65 * held),
    );
  }

  @override
  bool shouldRepaint(_SliderPainter old) => old.value != value || old.palette != palette;
}

/// A slider in a row, with its name and value.
class SliderRow extends StatelessWidget {
  const SliderRow({
    super.key,
    required this.text,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
    this.digits = 0,
  });

  final String text;
  final double value;
  final double min;
  final double max;
  final double step;
  final int digits;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Row(
      children: [
        SizedBox(
          width: 62,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: palette.text2),
          ),
        ),
        Expanded(
          child: SliderBar(
            label: text,
            value: (value - min) / (max - min),
            steps: ((max - min) / step).round(),
            onChanged: (fraction) {
              final next = min + (fraction * (max - min) / step).round() * step;
              onChanged(double.parse(next.toStringAsFixed(2)));
            },
          ),
        ),
        SizedBox(
          width: 42,
          child: Text(
            value.toStringAsFixed(digits),
            textAlign: TextAlign.right,
            style: Type.numbers.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: palette.text2,
            ),
          ),
        ),
      ],
    );
  }
}

/// A group of settings under a small heading.
class Field extends StatelessWidget {
  const Field({super.key, required this.label, required this.child, this.trailing});

  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 9),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: Type.label.copyWith(color: Palette.of(context).text2)),
              ),
              ?trailing,
            ],
          ),
        ),
        child,
      ],
    ),
  );
}

/// A choice in a wrapping row.
class ChoiceChip extends StatelessWidget {
  const ChoiceChip({
    super.key,
    required this.text,
    required this.selected,
    required this.onTap,
    this.icon,
    this.style,
    this.outlined = false,
    this.onRemove,
    this.removeLabel,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;
  final Glyph? icon;
  final TextStyle? style;
  final bool outlined;
  final VoidCallback? onRemove;
  final String? removeLabel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final ink = selected ? palette.onPrimary : (outlined ? palette.text2 : palette.text);
    return Pressable(
      onTap: onTap,
      selected: selected,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
        height: 38,
        padding: EdgeInsets.only(left: 15, right: onRemove != null ? 4 : 15),
        decoration: BoxDecoration(
          color: selected ? palette.primary : (outlined ? null : palette.fill),
          borderRadius: BorderRadius.circular(19),
          border: outlined ? Border.all(color: palette.line) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[LineIcon(icon!, size: 15, color: ink), const SizedBox(width: 5)],
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ).merge(style).copyWith(color: ink),
              ),
            ),
            if (onRemove != null)
              RoundButton(
                icon: Glyph.close,
                label: removeLabel ?? '',
                onTap: onRemove,
                size: 32,
                iconSize: 14,
                bare: true,
                color: ink.withValues(alpha: 0.75),
              ),
          ],
        ),
      ),
    );
  }
}
