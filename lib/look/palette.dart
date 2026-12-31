import 'package:flutter/widgets.dart';

import '../data/settings.dart';

/// The colours of controls and text. Each theme of the shelf has one, and the
/// reader's bars and sheets take theirs from the paper and ink of the page.
@immutable
class Palette {
  const Palette({
    required this.dark,
    required this.text,
    required this.text2,
    required this.text3,
    required this.line,
    required this.fill,
    required this.fill2,
    required this.raised,
    required this.sheet,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.onAccent,
    required this.danger,
  });

  factory Palette.page(PageTheme theme) {
    Color mix(double amount) => Color.lerp(theme.paper, theme.ink, amount)!;
    return Palette(
      dark: theme.dark,
      text: theme.ink,
      text2: mix(0.74),
      text3: mix(0.48),
      line: theme.ink.withValues(alpha: 0.12),
      fill: theme.ink.withValues(alpha: 0.065),
      fill2: theme.ink.withValues(alpha: 0.13),
      raised: theme.dark ? mix(0.18) : Color.lerp(theme.paper, const Color(0xFFFFFFFF), 0.8)!,
      sheet: theme.dark ? mix(0.055) : Color.lerp(theme.paper, const Color(0xFFFFFFFF), 0.35)!,
      primary: theme.ink,
      onPrimary: theme.paper,
      accent: theme.dark ? const Color(0xFFE58466) : const Color(0xFFD15B40),
      onAccent: const Color(0xFFFFFAF5),
      danger: theme.dark ? const Color(0xFFFF7B72) : const Color(0xFFC93A35),
    );
  }

  final bool dark;
  final Color text;
  final Color text2;
  final Color text3;
  final Color line;
  final Color fill;
  final Color fill2;

  /// The thumb of a switch, a selected segment.
  final Color raised;
  final Color sheet;
  final Color primary;
  final Color onPrimary;
  final Color accent;
  final Color onAccent;
  final Color danger;

  static Palette of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaletteScope>()!.palette;

  static Palette lerp(Palette a, Palette b, double t) {
    Color mix(Color Function(Palette) pick) => Color.lerp(pick(a), pick(b), t)!;
    return Palette(
      dark: t < 0.5 ? a.dark : b.dark,
      text: mix((p) => p.text),
      text2: mix((p) => p.text2),
      text3: mix((p) => p.text3),
      line: mix((p) => p.line),
      fill: mix((p) => p.fill),
      fill2: mix((p) => p.fill2),
      raised: mix((p) => p.raised),
      sheet: mix((p) => p.sheet),
      primary: mix((p) => p.primary),
      onPrimary: mix((p) => p.onPrimary),
      accent: mix((p) => p.accent),
      onAccent: mix((p) => p.onAccent),
      danger: mix((p) => p.danger),
    );
  }
}

/// Gives a palette to everything below it, along with text in its colour.
class PaletteScope extends InheritedWidget {
  PaletteScope({super.key, required this.palette, required Widget child})
    : super(
        child: DefaultTextStyle.merge(
          style: TextStyle(color: palette.text),
          child: child,
        ),
      );

  final Palette palette;

  @override
  bool updateShouldNotify(PaletteScope old) => old.palette != palette;
}

/// Moves to a new palette over a moment instead of at once.
class AnimatedPalette extends ImplicitlyAnimatedWidget {
  const AnimatedPalette({super.key, required this.palette, required this.child})
    : super(duration: const Duration(milliseconds: 320), curve: Curves.easeOut);

  final Palette palette;
  final Widget child;

  @override
  ImplicitlyAnimatedWidgetState<AnimatedPalette> createState() => _AnimatedPaletteState();
}

class _PaletteTween extends Tween<Palette> {
  _PaletteTween({super.begin});

  @override
  Palette lerp(double t) => t == 1 ? end! : Palette.lerp(begin!, end!, t);
}

class _AnimatedPaletteState extends AnimatedWidgetBaseState<AnimatedPalette> {
  _PaletteTween? _palette;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    _palette = visitor(
      _palette,
      widget.palette,
      (value) => _PaletteTween(begin: value as Palette),
    ) as _PaletteTween?;
  }

  @override
  Widget build(BuildContext context) =>
      PaletteScope(palette: _palette!.evaluate(animation), child: widget.child);
}
