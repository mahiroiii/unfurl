import 'dart:math';

import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../engine.dart';
import '../look/icon.dart';
import '../look/palette.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../native.dart';
import '../shelf/cover.dart';
import '../ui/check_row.dart';
import '../ui/controls.dart';
import '../ui/sheet.dart';

/// The table of contents. For plain-text books it can be tidied: headings
/// taken out, put back, or all returned to what the app found by itself.
class ContentsDrawer extends StatelessWidget {
  const ContentsDrawer({
    super.key,
    required this.open,
    required this.onClose,
    required this.book,
    required this.number,
    required this.engine,
    required this.onJump,
    required this.onDrop,
    required this.onRestore,
    required this.onReset,
  });

  final bool open;
  final VoidCallback onClose;
  final Book book;
  final int number;
  final Engine engine;
  final ValueChanged<int> onJump;
  final ValueChanged<Chapter> onDrop;
  final void Function(int start) onRestore;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Sheet(
    open: open,
    onClose: onClose,
    side: SheetSide.left,
    label: Term.contents.text,
    builder: (context) => _Contents(this),
  );
}

class _Contents extends StatefulWidget {
  const _Contents(this.drawer);

  final ContentsDrawer drawer;

  @override
  State<_Contents> createState() => _ContentsState();
}

class _ContentsState extends State<_Contents> with TickerProviderStateMixin {
  static const _row = 50.0;

  late final _edit = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  late final _leave = AnimationController(vsync: this, duration: const Duration(milliseconds: 230))
    ..addListener(() => setState(() {}));
  ScrollController? _scroll;
  bool _tidying = false;

  /// Where the row being taken out starts, while it folds away.
  int? _leaving;

  Engine get _engine => widget.drawer.engine;

  @override
  void dispose() {
    _edit.dispose();
    _leave.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  void _toggle() {
    Native.instance.haptic();
    setState(() => _tidying = !_tidying);
    _tidying ? _edit.forward() : _edit.reverse();
  }

  Future<void> _drop(Chapter chapter) async {
    if (_leaving != null) return;
    Native.instance.haptic('press');
    _leaving = chapter.start;
    await _leave.forward(from: 0).orCancel.catchError((_) {});
    widget.drawer.onDrop(chapter);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _engine,
    builder: (context, _) {
      final palette = Palette.of(context);
      final drawer = widget.drawer;
      final chapters = _engine.chapters;
      if (_leaving != null && !chapters.any((chapter) => chapter.start == _leaving)) {
        _leaving = null;
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 16, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SizedBox(
                  width: 58,
                  height: 84,
                  child: CoverArt(book: drawer.book, number: drawer.number, radius: 4),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        drawer.book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Type.title.copyWith(fontSize: 17),
                      ),
                      const SizedBox(height: 5),
                      ValueListenableBuilder(
                        valueListenable: _engine.place,
                        builder: (context, place, _) => Text(
                          formatPercent(place.progress, digits: 1),
                          style: Type.numbers.copyWith(fontSize: 12.5, color: palette.text3),
                        ),
                      ),
                    ],
                  ),
                ),
                if (drawer.book.isText && (chapters.isNotEmpty || _engine.cancelled.isNotEmpty))
                  Pressable(
                    onTap: _toggle,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                      decoration: BoxDecoration(
                        color: _tidying ? palette.accent : palette.fill,
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: Row(
                        children: [
                          LineIcon(
                            _tidying ? Glyph.check : Glyph.tidy,
                            size: 15,
                            color: _tidying ? palette.onAccent : palette.text2,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _tidying ? Term.done.text : Term.tidy.text,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _tidying ? palette.onAccent : palette.text2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(height: 0.8, color: palette.line),
          SizeTransition(
            sizeFactor: CurvedAnimation(parent: _edit, curve: Curves.easeOutCubic),
            child: Container(
              color: palette.fill,
              padding: const EdgeInsets.fromLTRB(20, 11, 20, 12),
              child: Text(
                Term.tidyHint.text,
                style: Type.small.copyWith(color: palette.text2, height: 1.55),
              ),
            ),
          ),
          Expanded(child: chapters.isEmpty && !_tidying ? _empty(palette) : _list(palette)),
        ],
      );
    },
  );

  Widget _empty(Palette palette) => Center(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(36, 0, 36, 60),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          LineIcon(Glyph.addHeading, size: 34, weight: 1.6, color: palette.text3),
          const SizedBox(height: 14),
          Text(Term.noChapters.text, style: Type.title.copyWith(fontSize: 17)),
          if (widget.drawer.book.isText) ...[
            const SizedBox(height: 7),
            Text(
              Term.noChaptersHint.text,
              textAlign: TextAlign.center,
              style: Type.small.copyWith(fontSize: 13, color: palette.text2, height: 1.6),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _list(Palette palette) {
    final chapters = _engine.chapters;
    final cancelled = _tidying ? _engine.cancelled : const <({int start, String title})>[];
    final changed =
        (_engine.marks?['add'] as List? ?? const []).isNotEmpty ||
        (_engine.marks?['cut'] as List? ?? const []).isNotEmpty;
    final extra = cancelled.isEmpty ? 0 : cancelled.length + 1;
    final reset = _tidying && changed ? 1 : 0;
    return LayoutBuilder(
      builder: (context, box) {
        // Opens with the current chapter in the middle.
        _scroll ??= ScrollController(
          initialScrollOffset: max(
            0,
            min(
              chapters.length * _row + 32 - box.maxHeight,
              _engine.place.value.chapterIndex * _row - box.maxHeight / 2 + _row,
            ),
          ),
        );
        return ValueListenableBuilder(
          valueListenable: _engine.place,
          builder: (context, place, _) => ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            itemCount: chapters.length + extra + reset,
            itemExtentBuilder: (index, _) {
              if (index >= chapters.length + extra + reset) return null;
              if (index < chapters.length &&
                  chapters[index].start == _leaving &&
                  _leaving != null) {
                return _row * (1 - Curves.easeInOut.transform(_leave.value));
              }
              return index >= chapters.length + extra ? 76 : _row;
            },
            itemBuilder: (context, index) {
              if (index < chapters.length) {
                return _chapter(palette, chapters[index], index, index == place.chapterIndex);
              }
              if (index < chapters.length + extra) {
                final at = index - chapters.length;
                return at == 0
                    ? _groupTitle(palette, Term.cancelledHeadings.text)
                    : _cancelledRow(palette, cancelled[at - 1]);
              }
              return Center(
                child: PillButton(
                  text: Term.resetHeadings.text,
                  icon: Glyph.reset,
                  height: 40,
                  kind: ButtonKind.plain,
                  onTap: widget.drawer.onReset,
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _chapter(Palette palette, Chapter chapter, int index, bool current) {
    final leaving = _leaving != null && chapter.start == _leaving;
    final fade = leaving ? 1 - _leave.value : 1.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.drawer.onJump(index),
      child: Opacity(
        opacity: fade,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  width: 4,
                  height: current ? 22 : 0,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    borderRadius: const BorderRadius.horizontal(right: Radius.circular(3)),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.only(left: 22 + min(chapter.level, 4) * 15, right: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        chapter.label.isEmpty ? '${index + 1}' : chapter.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: current ? FontWeight.w700 : FontWeight.w400,
                          color: current ? palette.text : palette.text2,
                        ),
                      ),
                    ),
                    if (chapter.manual)
                      Container(
                        margin: const EdgeInsets.only(left: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(color: palette.accent.withValues(alpha: 0.55)),
                        ),
                        child: Text(
                          Term.manual.text,
                          style: TextStyle(fontSize: 10.5, color: palette.accent),
                        ),
                      ),
                    SizeTransition(
                      axis: Axis.horizontal,
                      sizeFactor: _edit,
                      child: ScaleTransition(
                        scale: CurvedAnimation(parent: _edit, curve: Curves.easeOutBack),
                        child: RoundButton(
                          icon: Glyph.close,
                          label: '${Term.dropHeading.text} ${chapter.label}',
                          size: 40,
                          iconSize: 16,
                          bare: true,
                          color: palette.danger,
                          onTap: _tidying ? () => _drop(chapter) : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupTitle(Palette palette, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 0, 20, 7),
    child: Align(
      alignment: Alignment.bottomLeft,
      child: Text(text, style: Type.label.copyWith(color: palette.text3)),
    ),
  );

  Widget _cancelledRow(Palette palette, ({int start, String title}) item) => Padding(
    padding: const EdgeInsets.only(left: 22, right: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              color: palette.text3,
              decoration: TextDecoration.lineThrough,
              decorationColor: palette.text3,
            ),
          ),
        ),
        Pressable(
          onTap: () => widget.drawer.onRestore(item.start),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Text(
              Term.restore.text,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: palette.accent),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Lines numbered like the one just handled, to be handled with it.
class SimilarSheet extends StatefulWidget {
  const SimilarSheet({
    super.key,
    required this.similar,
    required this.cancelling,
    required this.onClose,
    required this.onApply,
  });

  /// Null while closed.
  final Similar? similar;
  final bool cancelling;
  final VoidCallback onClose;
  final ValueChanged<List<Passage>> onApply;

  @override
  State<SimilarSheet> createState() => _SimilarSheetState();
}

class _SimilarSheetState extends State<SimilarSheet> {
  Similar? _shown;
  final _chosen = <int>{};

  @override
  void didUpdateWidget(SimilarSheet old) {
    super.didUpdateWidget(old);
    if (widget.similar == null || widget.similar == _shown) return;
    _shown = widget.similar;
    _chosen
      ..clear()
      ..addAll([
        for (final (index, item) in _shown!.items.indexed)
          if (item.on) index,
      ]);
  }

  @override
  Widget build(BuildContext context) => Sheet(
    open: widget.similar != null,
    onClose: widget.onClose,
    maxHeight: 0.80,
    label: widget.cancelling ? Term.similarDropTitle.text : Term.similarSetTitle.text,
    builder: (context) => _content(context, _shown!),
  );

  Widget _content(BuildContext context, Similar similar) {
    final palette = Palette.of(context);
    final items = similar.items;
    final all = _chosen.length == items.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 12, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.cancelling ? Term.similarDropTitle.text : Term.similarSetTitle.text,
                      style: Type.title.copyWith(fontSize: 19),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.cancelling
                          ? '“${similar.pattern}”'
                          : '“${similar.pattern}”  ${Term.similarHint.text}',
                      style: Type.small.copyWith(color: palette.text2),
                    ),
                  ],
                ),
              ),
              Pressable(
                onTap: () => setState(() {
                  _chosen.clear();
                  if (!all) _chosen.addAll(Iterable.generate(items.length));
                }),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    all ? Term.selectNone.text : Term.selectAll.text,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: palette.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Flexible(
          child: ListView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: items.length < 30,
            itemExtent: 46,
            itemCount: items.length,
            itemBuilder: (context, index) => CheckRow(
              text: items[index].title,
              on: _chosen.contains(index),
              onChanged: (on) => setState(() => on ? _chosen.add(index) : _chosen.remove(index)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
          child: PillButton(
            text: widget.cancelling
                ? Term.dropCount({'n': _chosen.length})
                : Term.setCount({'n': _chosen.length}),
            icon: widget.cancelling ? Glyph.dropHeading : Glyph.addHeading,
            kind: ButtonKind.accent,
            onTap: _chosen.isEmpty
                ? null
                : () =>
                      widget.onApply([for (final index in _chosen.toList()..sort()) items[index]]),
          ),
        ),
      ],
    );
  }
}
