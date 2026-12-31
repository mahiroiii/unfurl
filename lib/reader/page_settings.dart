import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/library.dart';
import '../data/settings.dart';
import '../look/icon.dart';
import '../look/palette.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../native.dart';
import '../ui/controls.dart';
import '../ui/sheet.dart';
import '../ui/toast.dart';
import 'brightness.dart';

/// Imported typefaces, loaded so that their names show in themselves.
abstract final class _FontPreviews {
  static final _loaded = <String>{};

  static Future<void> load(Library library, CustomFont font) async {
    if (!_loaded.add(font.name) || font.file.toLowerCase().contains('.woff')) return;
    try {
      final loader = FontLoader(font.name)
        ..addFont(library.readFont(font).then((bytes) => ByteData.sublistView(bytes)));
      await loader.load();
    } on Exception {
      // Its name shows in the system's typeface.
    }
  }
}

/// How the page looks; every change shows at once on the page behind it.
class PageSettingsSheet extends StatelessWidget {
  const PageSettingsSheet({
    super.key,
    required this.open,
    required this.onClose,
    required this.settings,
    required this.library,
    required this.brightness,
    required this.curl,
  });

  final bool open;
  final VoidCallback onClose;
  final Settings settings;
  final Library library;

  /// The chosen slider level, or negative to follow the system.
  final ValueNotifier<double> brightness;

  /// Whether this device can draw page curls.
  final bool curl;

  @override
  Widget build(BuildContext context) => Sheet(
    open: open,
    onClose: onClose,
    dim: 0.05,
    maxHeight: 0.62,
    label: Term.pageLook.text,
    builder: (context) =>
        ListenableBuilder(listenable: Listenable.merge([settings, library]), builder: _content),
  );

  Future<void> _addFont() async {
    final files = await Native.instance.pick();
    if (files.isEmpty) return;
    try {
      final font = await library.addFont(files.first);
      if (font == null) throw const FormatException('Not a font');
      await _FontPreviews.load(library, font);
      settings.set({'fontFamily': 'custom:${font.name}'});
    } on Exception {
      Toasts.instance.show(Term.fontFailed.text);
    }
  }

  void _removeFont(CustomFont font) {
    settings.set({'fontFamily': 'default'});
    library.removeFont(font);
  }

  Widget _content(BuildContext context, _) {
    final palette = Palette.of(context);
    final s = settings;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
      shrinkWrap: true,
      children: [
        // Five light ones, then five dark ones.
        for (var start = 0; start < pageThemes.length; start += 5) ...[
          Row(
            children: [
              for (final theme in pageThemes.skip(start).take(5))
                Expanded(
                  child: _PaperSwatch(
                    theme: theme,
                    selected: theme.id == s.pageTheme.id,
                    onTap: () => s.choosePageTheme(theme),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        _BrightnessRow(level: brightness),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(Term.fontSize.text, style: const TextStyle(fontWeight: FontWeight.w500)),
            ),
            _FontSizeStepper(value: s.fontSize, onChanged: (value) => s.set({'fontSize': value})),
          ],
        ),
        Field(
          label: Term.typeface.text,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (id, name, family) in [
                ('default', Term.fontDefault.text, null),
                ('serif', Term.serif.text, Type.serif),
                ('sans', Term.sans.text, null),
              ])
                ChoiceChip(
                  text: name,
                  selected: s.fontFamily == id,
                  style: TextStyle(fontFamily: family),
                  onTap: () => s.set({'fontFamily': id}),
                ),
              for (final font in library.fonts)
                FutureBuilder(
                  future: _FontPreviews.load(library, font),
                  builder: (context, _) {
                    final id = 'custom:${font.name}';
                    return ChoiceChip(
                      text: font.name,
                      selected: s.fontFamily == id,
                      style: TextStyle(fontFamily: font.name),
                      onTap: () => s.set({'fontFamily': id}),
                      onRemove: s.fontFamily == id ? () => _removeFont(font) : null,
                      removeLabel: Term.removeFont.text,
                    );
                  },
                ),
              ChoiceChip(
                text: Term.addFont.text,
                selected: false,
                outlined: true,
                icon: Glyph.plus,
                onTap: _addFont,
              ),
            ],
          ),
        ),
        Field(
          label: Term.spacing.text,
          child: Column(
            children: [
              SliderRow(
                text: Term.lineHeight.text,
                value: s.lineHeight,
                min: 1.2,
                max: 2.6,
                step: 0.05,
                digits: 2,
                onChanged: (value) => s.set({'lineHeight': value}),
              ),
              SliderRow(
                text: Term.paragraphs.text,
                value: s.paraSpacing,
                min: 0,
                max: 30,
                step: 1,
                onChanged: (value) => s.set({'paraSpacing': value}),
              ),
              SliderRow(
                text: Term.letters.text,
                value: s.letterSpacing,
                min: 0,
                max: 4,
                step: 0.5,
                digits: 1,
                onChanged: (value) => s.set({'letterSpacing': value}),
              ),
              SliderRow(
                text: Term.margin.text,
                value: s.margin,
                min: 8,
                max: 64,
                step: 2,
                onChanged: (value) => s.set({'margin': value}),
              ),
            ],
          ),
        ),
        Field(
          label: Term.page.text,
          child: Column(
            children: [
              SwitchRow(
                text: Term.indent.text,
                value: s.indent,
                onChanged: (value) => s.set({'indent': value}),
              ),
              SwitchRow(
                text: Term.justify.text,
                value: s.justify,
                onChanged: (value) => s.set({'justify': value}),
              ),
              SwitchRow(
                text: Term.bold.text,
                value: s.bold,
                onChanged: (value) => s.set({'bold': value}),
              ),
            ],
          ),
        ),
        Field(
          label: Term.pageTurn.text,
          child: Segmented(
            value: s.animation,
            onChanged: (value) => s.set({'animation': value}),
            options: [
              ('none', Term.none.text, true),
              ('sliding', Term.slide.text, true),
              ('overlay', Term.overlay.text, true),
              ('mimical', Term.curl.text, curl),
            ],
          ),
        ),
        if (!curl)
          Padding(
            padding: const EdgeInsets.only(top: 7, left: 2),
            child: Text(Term.curlNeeds.text, style: Type.small.copyWith(color: palette.text3)),
          ),
        Field(
          label: Term.readingMode.text,
          child: Segmented(
            value: s.scrolling,
            onChanged: (value) => s.set({'readerMode': value ? 'scroll' : 'paged'}),
            options: [(false, Term.paged.text, true), (true, Term.scrolling.text, true)],
          ),
        ),
        Field(
          label: Term.reading.text,
          child: Column(
            children: [
              SwitchRow(
                text: Term.volumeKeys.text,
                value: s.volumeKeys,
                onChanged: (value) => s.set({'volumeKeys': value}),
              ),
              SwitchRow(
                text: Term.keepAwake.text,
                value: s.keepAwake,
                onChanged: (value) => s.set({'keepAwake': value}),
              ),
              SwitchRow(
                text: Term.hideBars.text,
                value: s.immersive,
                onChanged: (value) => s.set({'immersive': value}),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PaperSwatch extends StatelessWidget {
  const _PaperSwatch({required this.theme, required this.selected, required this.onTap});

  final PageTheme theme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Pressable(
      onTap: onTap,
      selected: selected,
      label: theme.name.text,
      depth: 0.09,
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(end: selected ? 1 : 0),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutBack,
            builder: (context, t, child) => Container(
              width: 52,
              height: 52,
              padding: EdgeInsets.all(4 * t.clamp(0.0, 1.2)),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: palette.accent.withValues(alpha: t.clamp(0.0, 1.0)),
                  width: 2.2,
                ),
              ),
              child: child,
            ),
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: theme.paper,
                shape: BoxShape.circle,
                border: Border.all(color: palette.line),
              ),
              child: Text(
                language == Language.en ? 'Aa' : '文',
                style: Type.title.copyWith(fontSize: 17, color: theme.ink),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            theme.name.text,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11.5,
              color: selected ? palette.text : palette.text2,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrightnessRow extends StatefulWidget {
  const _BrightnessRow({required this.level});

  final ValueNotifier<double> level;

  @override
  State<_BrightnessRow> createState() => _BrightnessRowState();
}

class _BrightnessRowState extends State<_BrightnessRow> {
  // While following the system the slider sits where the screen already is,
  // so taking it over does not make the screen jump.
  double _system = 0.5;

  @override
  void initState() {
    super.initState();
    Native.instance.systemBrightness().then((light) {
      if (mounted && light >= 0) setState(() => _system = lightToLevel(light));
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.level,
    builder: (context, level, _) {
      final palette = Palette.of(context);
      final automatic = level < 0;
      return Row(
        children: [
          LineIcon(Glyph.dim, size: 18, color: palette.text2),
          const SizedBox(width: 6),
          Expanded(
            child: SliderBar(
              label: Term.brightness.text,
              value: automatic ? _system : level,
              onChanged: (value) => widget.level.value = value,
            ),
          ),
          const SizedBox(width: 6),
          LineIcon(Glyph.sun, size: 20, color: palette.text2),
          const SizedBox(width: 12),
          ChoiceChip(
            text: Term.auto.text,
            selected: automatic,
            onTap: () => widget.level.value = automatic ? _system : -1,
          ),
        ],
      );
    },
  );
}

/// Smaller and larger, with the size rolling between them.
class _FontSizeStepper extends StatelessWidget {
  const _FontSizeStepper({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    Widget step(Glyph icon, int by) => RoundButton(
      icon: icon,
      label: '${Term.fontSize.text} ${by > 0 ? '+' : '−'}',
      size: 44,
      iconSize: 20,
      bare: true,
      onTap: value + by < 12 || value + by > 36
          ? null
          : () {
              Native.instance.haptic();
              onChanged(value + by);
            },
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(color: palette.fill, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          step(Glyph.smaller, -1),
          SizedBox(
            width: 38,
            height: 30,
            child: ClipRect(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: value.toDouble()),
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                builder: (context, at, _) => Stack(
                  children: [
                    for (final number in {at.floor(), at.ceil()})
                      Positioned.fill(
                        top: (number - at) * 30,
                        bottom: -(number - at) * 30,
                        child: Center(
                          child: Text(
                            '$number',
                            style: Type.numbers.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          step(Glyph.larger, 1),
        ],
      ),
    );
  }
}
