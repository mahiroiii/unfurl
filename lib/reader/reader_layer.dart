import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../data/library.dart';
import '../data/settings.dart';
import '../engine.dart';
import '../look/icon.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../native.dart';
import '../ui/back.dart';
import '../ui/controls.dart';
import '../ui/toast.dart';
import 'brightness.dart';
import 'contents.dart';
import 'page_settings.dart';
import 'selection_bar.dart';

enum _Panel { none, contents, settings }

/// The interface over an open book: bars, contents, settings and the toolbar
/// for selected text. The page itself lies below, and takes every touch as
/// long as nothing here is open.
class ReaderLayer extends StatefulWidget {
  const ReaderLayer({
    super.key,
    required this.book,
    required this.number,
    required this.engine,
    required this.library,
    required this.settings,
    required this.active,
    required this.onClose,
  });

  final Book book;
  final int number;
  final Engine engine;
  final Library library;
  final Settings settings;

  /// Whether the page is on screen; false while the book opens or closes.
  final bool active;
  final VoidCallback onClose;

  @override
  State<ReaderLayer> createState() => _ReaderLayerState();
}

class _ReaderLayerState extends State<ReaderLayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _bars = AnimationController.unbounded(vsync: this, value: 0);
  final _brightness = ValueNotifier<double>(-1);
  bool _barsOpen = false;
  _Panel _panel = _Panel.none;
  double? _seek;
  Similar? _similar;
  bool _similarCancels = false;
  Offset? _stamp;

  Engine get _engine => widget.engine;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine.onTap = _showBars;
    _engine.onEdge = (direction) => Toasts.instance.show(
      direction > 0 ? Term.lastPage.text : Term.firstPage.text,
      id: 'edge',
      duration: const Duration(milliseconds: 1500),
    );
    Native.instance.onVolumeKey = (direction) {
      if (_barsOpen) _hideBars();
      _engine.turn(direction);
    };
    _brightness.addListener(_applyBrightness);
    widget.settings.addListener(_applyWindow);
    _applyWindow();
  }

  @override
  void didUpdateWidget(ReaderLayer old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      if (!widget.active) {
        _panel = _Panel.none;
        _similar = null;
        _hideBars();
      }
      _applyWindow();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A brightness of one's own lasts while the app is on screen.
    if (state == AppLifecycleState.hidden) _brightness.value = -1;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.settings.removeListener(_applyWindow);
    Toasts.instance.lift.value = 0;
    _engine
      ..onTap = null
      ..onEdge = null;
    Native.instance
      ..onVolumeKey = null
      ..window(immersive: false, keepAwake: false, volumeKeys: false, brightness: -1)
      ..engineView(touch: false);
    _bars.dispose();
    _brightness.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- window

  bool get _covered => _barsOpen || _panel != _Panel.none || _similar != null;

  void _applyWindow() {
    final settings = widget.settings;
    Native.instance
      ..window(
        dark: settings.pageTheme.dark,
        color: settings.pageTheme.paper,
        immersive: widget.active && settings.immersive && !_covered,
        keepAwake: settings.keepAwake,
        volumeKeys: widget.active && settings.volumeKeys && !_covered,
      )
      ..engineView(touch: widget.active && !_covered, paper: settings.pageTheme.paper);
  }

  void _applyBrightness() {
    final level = _brightness.value;
    Native.instance.window(brightness: level < 0 ? -1 : levelToLight(level));
  }

  void _showBars() {
    if (!widget.active) return;
    _engine.clearSelection();
    setState(() => _barsOpen = true);
    Toasts.instance.lift.value = _BarLayer.height;
    _bars.spring(1, Springs.sheet);
    _applyWindow();
  }

  void _hideBars() {
    if (!_barsOpen) return;
    setState(() => _barsOpen = false);
    Toasts.instance.lift.value = 0;
    _bars.spring(0, Springs.sheet);
    _applyWindow();
  }

  void _openPanel(_Panel panel) {
    setState(() => _panel = panel);
    _applyWindow();
  }

  void _closePanel() {
    setState(() {
      _panel = _Panel.none;
      _similar = null;
    });
    _applyWindow();
  }

  // -------------------------------------------------------------- headings

  Future<void> _setHeading(Passage passage) async {
    final before = _engine.marks;
    final box = _engine.selection.value?.box;
    Native.instance.haptic('stamp');
    setState(() => _stamp = box?.center);
    _engine.clearSelection();
    _engine.selection.value = null;
    // The seal comes down first, then the page turns to the new chapter.
    await Future<void>.delayed(const Duration(milliseconds: 260));
    if (!await _try(() => _engine.setHeadings([passage], passage.start))) return;
    await _offerMore(
      passage.start,
      before,
      cancel: false,
      text: Term.headingSet.text,
      detail: passage.title,
      offset: passage.start,
    );
  }

  Future<void> _dropHeading(int start, String title, {int? offset}) async {
    final before = _engine.marks;
    Native.instance.haptic('press');
    _engine.clearSelection();
    _engine.selection.value = null;
    if (!await _try(() => _engine.dropHeadings([start], offset: offset))) return;
    await _offerMore(
      start,
      before,
      cancel: true,
      text: Term.headingDropped.text,
      detail: title,
      offset: offset,
    );
  }

  Future<bool> _try(Future<bool> Function() change) async {
    try {
      return await change() && mounted;
    } on Object {
      if (mounted) Toasts.instance.show(Term.error.text);
      return false;
    }
  }

  /// Tells what was done, with a way back, and offers to do the same to
  /// lines numbered alike.
  Future<void> _offerMore(
    int start,
    Map<String, Object?>? before, {
    required bool cancel,
    required String text,
    required String detail,
    required int? offset,
  }) async {
    Similar? similar;
    try {
      similar = await _engine.similar(start, cancel: cancel);
    } on Object {
      similar = null;
    }
    if (!mounted) return;
    final more = similar?.items.where((item) => item.on).length ?? 0;
    final words = {'n': more, 'p': similar?.pattern ?? ''};
    Toasts.instance.show(
      more > 0 ? '$text  $detail' : text,
      id: 'heading',
      icon: cancel ? Glyph.dropHeading : Glyph.addHeading,
      detail: more > 0 ? (cancel ? Term.similarToDrop(words) : Term.similarToSet(words)) : detail,
      duration: Duration(seconds: more > 0 ? 9 : 5),
      actions: [
        if (more > 0)
          ToastAction(Term.review.text, () {
            setState(() {
              _similar = similar;
              _similarCancels = cancel;
            });
            _applyWindow();
          }),
        ToastAction(Term.undo.text, () => _try(() => _engine.restoreMarks(before, offset: offset))),
      ],
    );
  }

  Future<void> _applySimilar(List<Passage> items) async {
    final before = _engine.marks;
    final cancel = _similarCancels;
    _closePanel();
    final done = await _try(
      () => cancel
          ? _engine.dropHeadings([for (final item in items) item.start])
          : _engine.setHeadings(items, _offset),
    );
    if (!done) return;
    Native.instance.haptic('stamp');
    Toasts.instance.show(
      cancel ? Term.headingsDropped({'n': items.length}) : Term.headingsSet({'n': items.length}),
      id: 'heading',
      icon: Glyph.check,
      duration: const Duration(seconds: 5),
      actions: [ToastAction(Term.undo.text, () => _try(() => _engine.restoreMarks(before)))],
    );
  }

  int get _offset => (_engine.place.value.position?['offset'] as num? ?? 0).toInt();

  void _restoreHeading(int start) {
    final marks = _engine.marks;
    final cut = [...(marks?['cut'] as List? ?? const [])]..remove(start);
    _try(() => _engine.restoreMarks({...?marks, 'cut': cut}));
  }

  void _resetHeadings() {
    final before = _engine.marks;
    _try(() => _engine.restoreMarks(null)).then((done) {
      if (!done) return;
      Toasts.instance.show(
        Term.resetHeadings.text,
        id: 'heading',
        icon: Glyph.reset,
        duration: const Duration(seconds: 6),
        actions: [ToastAction(Term.undo.text, () => _try(() => _engine.restoreMarks(before)))],
      );
    });
  }

  // ------------------------------------------------------------------ view

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.settings, _engine]),
    builder: (context, _) => AnimatedPalette(
      palette: Palette.page(widget.settings.pageTheme),
      child: BackHandler(
        active: widget.active,
        onBack: () {
          // The first step back puts away what is open over the page.
          _barsOpen && !widget.settings.immersive ? _hideBars() : widget.onClose();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_barsOpen)
              Listener(behavior: HitTestBehavior.opaque, onPointerDown: (_) => _hideBars()),
            AnimatedBuilder(
              animation: _bars,
              builder: (context, child) => IgnorePointer(
                ignoring: !_barsOpen,
                child: _bars.value > 0.001 ? child : const SizedBox.shrink(),
              ),
              child: _BarLayer(bars: _bars, topBar: _topBar(), bottomBar: _bottomBar()),
            ),
            if (widget.active)
              ValueListenableBuilder(
                valueListenable: _engine.selection,
                builder: (context, selection, _) => selection == null || _covered
                    ? const SizedBox.shrink()
                    : SelectionBar(
                        selection: selection,
                        isText: widget.book.isText,
                        onSet: _setHeading,
                        onDrop: _dropHeading,
                        onCopy: (text) {
                          Clipboard.setData(ClipboardData(text: text));
                          _engine.clearSelection();
                          Toasts.instance.show(Term.copied.text, icon: Glyph.check);
                        },
                      ),
              ),
            if (_stamp case final at?)
              Stamp(key: ValueKey(at), at: at, onDone: () => setState(() => _stamp = null)),
            ContentsDrawer(
              open: _panel == _Panel.contents,
              onClose: _closePanel,
              book: widget.book,
              number: widget.number,
              engine: _engine,
              onJump: (index) {
                _closePanel();
                _hideBars();
                _engine.jump(index);
              },
              onDrop: (chapter) => _dropHeading(chapter.start, chapter.label),
              onRestore: _restoreHeading,
              onReset: _resetHeadings,
            ),
            PageSettingsSheet(
              open: _panel == _Panel.settings,
              onClose: _closePanel,
              settings: widget.settings,
              library: widget.library,
              brightness: _brightness,
              curl: _engine.curlSupported,
            ),
            SimilarSheet(
              similar: _similar,
              cancelling: _similarCancels,
              onClose: _closePanel,
              onApply: _applySimilar,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _topBar() => ValueListenableBuilder(
    valueListenable: _engine.place,
    builder: (context, place, _) {
      final palette = Palette.of(context);
      return Row(
        children: [
          RoundButton(
            icon: Glyph.back,
            label: Term.back.text,
            bare: true,
            iconSize: 24,
            drawn: _bars,
            onTap: widget.onClose,
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Type.title.copyWith(fontSize: 16),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  layoutBuilder: (child, previous) =>
                      Stack(alignment: Alignment.centerLeft, children: [...previous, ?child]),
                  child: Text(
                    place.chapter,
                    key: ValueKey(place.chapter),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Type.small.copyWith(color: palette.text2),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _bottomBar() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          RoundButton(
            icon: Glyph.previous,
            label: Term.previousChapter.text,
            bare: true,
            drawn: _bars,
            onTap: () => _engine.stepChapter(-1),
          ),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: _engine.place,
              builder: (context, place, _) => _SeekBar(
                value: _seek ?? place.progress,
                seeking: _seek != null,
                onChanged: (value) => setState(() => _seek = value),
                onChangeEnd: (value) {
                  _engine.seek(value);
                  // Hold the thumb there until the page has caught up.
                  late final VoidCallback caught;
                  caught = () {
                    _engine.place.removeListener(caught);
                    if (mounted) setState(() => _seek = null);
                  };
                  _engine.place.addListener(caught);
                },
              ),
            ),
          ),
          RoundButton(
            icon: Glyph.next,
            label: Term.nextChapter.text,
            bare: true,
            drawn: _bars,
            onTap: () => _engine.stepChapter(1),
          ),
        ],
      ),
      Row(
        children: [
          for (final (icon, text, action) in [
            (Glyph.list, Term.contents.text, () => _openPanel(_Panel.contents)),
            (
              widget.settings.pageTheme.dark ? Glyph.sun : Glyph.moon,
              widget.settings.pageTheme.dark ? Term.day.text : Term.night.text,
              widget.settings.toggleNight,
            ),
            (Glyph.type, Term.settings.text, () => _openPanel(_Panel.settings)),
          ])
            Expanded(
              child: Builder(
                builder: (context) => Pressable(
                  onTap: action,
                  depth: 0.08,
                  child: SizedBox(
                    height: 58,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 320),
                          transitionBuilder: (child, animation) => RotationTransition(
                            turns: Tween(begin: 0.72, end: 1.0).animate(animation),
                            child: ScaleTransition(scale: animation, child: child),
                          ),
                          child: LineIcon(icon, key: ValueKey(icon), size: 21, drawn: _bars),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          text,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: Palette.of(context).text2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );
}

/// Two cards of paper that slide in from the top and the bottom.
class _BarLayer extends StatelessWidget {
  const _BarLayer({required this.bars, required this.topBar, required this.bottomBar});

  final Animation<double> bars;
  final Widget topBar;
  final Widget bottomBar;

  /// About how high the bottom bar is.
  static const height = 108.0;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final insets = Native.instance.insets.value;
    Widget card({required bool top, required EdgeInsets padding, required Widget child}) =>
        AnimatedBuilder(
          animation: bars,
          builder: (context, child) => FractionalTranslation(
            translation: Offset(0, (top ? -1.08 : 1.08) * (1 - bars.value.clamp(0.0, 1.02))),
            child: child,
          ),
          child: Listener(
            // Touches on a bar are not touches beside it.
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: double.infinity,
              padding: padding,
              decoration: BoxDecoration(
                color: palette.sheet,
                borderRadius: top
                    ? const BorderRadius.vertical(bottom: Radius.circular(24))
                    : const BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: Color.fromRGBO(0, 0, 0, palette.dark ? 0.42 : 0.13),
                    blurRadius: 30,
                  ),
                ],
              ),
              child: child,
            ),
          ),
        );
    return Stack(
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: card(
            top: true,
            padding: EdgeInsets.fromLTRB(insets.left + 6, insets.top + 4, insets.right + 18, 9),
            child: topBar,
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: card(
            top: false,
            padding: EdgeInsets.fromLTRB(insets.left + 10, 9, insets.right + 10, insets.bottom + 6),
            child: bottomBar,
          ),
        ),
      ],
    );
  }
}

/// The slider through the book, with the target shown above the thumb.
class _SeekBar extends StatelessWidget {
  const _SeekBar({
    required this.value,
    required this.seeking,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double value;
  final bool seeking;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return LayoutBuilder(
      builder: (context, box) => Stack(
        clipBehavior: Clip.none,
        children: [
          SliderBar(
            label: Term.progress.text,
            value: value,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
          Positioned(
            left: 13 + (box.maxWidth - 26) * value - 40,
            width: 80,
            bottom: 42,
            child: IgnorePointer(
              child: AnimatedScale(
                scale: seeking ? 1 : 0,
                alignment: Alignment.bottomCenter,
                duration: const Duration(milliseconds: 220),
                curve: seeking ? Curves.easeOutBack : Curves.easeIn,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                    decoration: BoxDecoration(
                      color: palette.accent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      formatPercent(value, digits: 1),
                      style: Type.numbers.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: palette.onAccent,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
