import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../data/settings.dart';
import '../look/backdrop.dart';
import '../look/icon.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/scene.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../native.dart';
import '../ui/controls.dart';
import '../ui/sheet.dart';
import '../ui/line_input.dart';
import 'cover.dart';

/// Themes and the shelf's own settings.
class LibrarySheet extends StatelessWidget {
  const LibrarySheet({
    super.key,
    required this.open,
    required this.onClose,
    required this.settings,
    required this.scene,
    required this.version,
  });

  final bool open;
  final VoidCallback onClose;
  final Settings settings;
  final Scene scene;
  final String version;

  @override
  Widget build(BuildContext context) => Sheet(
    open: open,
    onClose: onClose,
    dim: 0.18,
    maxHeight: 0.74,
    label: Term.settings.text,
    builder: (context) =>
        ListenableBuilder(listenable: settings, builder: (context, _) => _content(context)),
  );

  /// Shows a theme at once, wherever it belongs.
  void _choose(BuildContext context, Scene next, Offset point) {
    if (next.id == scene.id) return;
    Native.instance.haptic('press');
    Reveal.of(context).from(point, () {
      settings.set({
        next.dark ? 'darkScene' : 'lightScene': next.id,
        if (next.dark != scene.dark) 'appearance': next.dark ? 'dark' : 'light',
      });
    });
  }

  Widget _content(BuildContext context) {
    final palette = Palette.of(context);
    Widget row(bool dark) => SizedBox(
      height: 168,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        children: [
          for (final (index, item) in scenes.where((s) => s.dark == dark).indexed)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Appear(
                delay: Duration(milliseconds: 60 + 50 * index),
                offset: const Offset(34, 0),
                child: _SceneCard(
                  scene: item,
                  selected: item.id == scene.id,
                  standby: item.id == (dark ? settings.darkScene : settings.lightScene),
                  moving: settings.ambient,
                  onTap: (point) => _choose(context, item, point),
                ),
              ),
            ),
        ],
      ),
    );
    Widget padded(Widget child) =>
        Padding(padding: const EdgeInsets.symmetric(horizontal: 22), child: child);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 26),
      children: [
        padded(Text(Term.theme.text, style: Type.title.copyWith(fontSize: 21))),
        const SizedBox(height: 14),
        padded(
          Segmented(
            value: settings.appearance,
            onChanged: (value) {
              final centre = MediaQuery.sizeOf(context).center(Offset.zero);
              Reveal.of(context).from(centre, () => settings.set({'appearance': value}));
            },
            options: [
              ('system', Term.followSystem.text, true),
              ('light', Term.light.text, true),
              ('dark', Term.dark.text, true),
            ],
          ),
        ),
        const SizedBox(height: 16),
        row(false),
        const SizedBox(height: 12),
        row(true),
        const SizedBox(height: 8),
        padded(
          SwitchRow(
            text: Term.ambient.text,
            hint: Term.ambientHint.text,
            value: settings.ambient,
            onChanged: (value) => settings.set({'ambient': value}),
          ),
        ),
        padded(
          Field(
            label: Term.shelfStyle.text,
            child: Segmented(
              value: settings.shelf3D,
              onChanged: (value) => settings.set({'shelfStyle': value ? 'shelf' : 'grid'}),
              options: [(true, Term.shelf3D.text, true), (false, Term.grid.text, true)],
            ),
          ),
        ),
        padded(
          Field(
            label: Term.spineStyle.text,
            child: Segmented(
              value: settings.tintedSpines,
              onChanged: (value) => settings.set({'spineStyle': value ? 'tint' : 'paper'}),
              options: [(false, Term.minimal.text, true), (true, Term.coverColors.text, true)],
            ),
          ),
        ),
        padded(
          Field(
            label: Term.sort.text,
            child: Segmented(
              value: settings.sort,
              onChanged: (value) => settings.set({'sort': value}),
              options: [
                ('recent', Term.recentlyRead.text, true),
                ('added', Term.recentlyAdded.text, true),
                ('title', Term.byTitle.text, true),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        padded(
          Text(
            '${language == Language.en ? 'Unfurl' : '卷舒 · Unfurl'}   ${Term.version({'v': version})}\n${Term.engineNote.text}',
            textAlign: TextAlign.center,
            style: Type.small.copyWith(color: palette.text3, height: 1.7),
          ),
        ),
      ],
    );
  }
}

/// A small window onto a theme, alive like the real thing.
class _SceneCard extends StatelessWidget {
  const _SceneCard({
    required this.scene,
    required this.selected,
    required this.standby,
    required this.moving,
    required this.onTap,
  });

  final Scene scene;
  final bool selected;

  /// Used when the system switches between day and night.
  final bool standby;
  final bool moving;
  final ValueChanged<Offset> onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final ink = scene.palette.text;
    return Pressable(
      onTap: null,
      onTapAt: onTap,
      selected: selected,
      label: scene.name.text,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOut,
            width: 96,
            height: 136,
            padding: EdgeInsets.all(selected ? 3 : 0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected ? palette.accent : palette.line,
                width: selected ? 2.2 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(selected ? 15 : 19),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Backdrop(scene: scene, moving: moving, scale: 0.42, floor: 0.72),
                  Align(
                    alignment: const Alignment(0, 0.52),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final (height, shade) in const [
                          (42.0, 0.86),
                          (48.0, 1.0),
                          (39.0, 0.92),
                        ])
                          Container(
                            width: 10,
                            height: height,
                            margin: const EdgeInsets.symmetric(horizontal: 1.2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(1.5),
                              color: Color.lerp(
                                const Color(0xFF000000),
                                Color.lerp(const Color(0xFFF8F4EA), scene.bookLight, 0.5),
                                shade,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: scene.floor,
                                  blurRadius: 6,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (selected)
                    Align(
                      alignment: const Alignment(0.82, -0.86),
                      child: Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: palette.accent, shape: BoxShape.circle),
                        child: LineIcon(Glyph.check, size: 13, weight: 3, color: palette.onAccent),
                      ),
                    )
                  else if (standby)
                    Align(
                      alignment: const Alignment(0.80, -0.86),
                      child: LineIcon(
                        scene.dark ? Glyph.moon : Glyph.sun,
                        size: 15,
                        color: ink.withValues(alpha: 0.8),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            scene.name.text,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? palette.text : palette.text2,
            ),
          ),
        ],
      ),
    );
  }
}

enum _BookMode { view, rename, confirm }

/// Details of one book, with reading, renaming and removing.
class BookSheet extends StatefulWidget {
  const BookSheet({
    super.key,
    required this.book,
    required this.number,
    required this.onClose,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
  });

  final Book? book;
  final int number;
  final VoidCallback onClose;
  final ValueChanged<Book> onOpen;
  final void Function(Book book, String title) onRename;
  final ValueChanged<Book> onDelete;

  @override
  State<BookSheet> createState() => _BookSheetState();
}

class _BookSheetState extends State<BookSheet> {
  late Book? _shown = widget.book;
  late int _number = widget.number;
  _BookMode _mode = _BookMode.view;
  final _title = TextEditingController();

  @override
  void didUpdateWidget(BookSheet old) {
    super.didUpdateWidget(old);
    if (widget.book == null) return;
    if (old.book?.id != widget.book!.id) _mode = _BookMode.view;
    _shown = widget.book;
    _number = widget.number;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  void _rename() {
    widget.onRename(_shown!, _title.text);
    setState(() => _mode = _BookMode.view);
  }

  @override
  Widget build(BuildContext context) => Sheet(
    open: widget.book != null,
    onClose: () {
      if (_mode == _BookMode.view) return widget.onClose();
      setState(() => _mode = _BookMode.view);
    },
    label: Term.details.text,
    builder: (context) => _shown == null ? const SizedBox.shrink() : _content(context, _shown!),
  );

  Widget _content(BuildContext context, Book book) {
    final palette = Palette.of(context);
    final renaming = _mode == _BookMode.rename;
    final details = [
      (Term.format.text, book.format),
      (Term.size.text, formatSize(book.size)),
      if (book.publisher.isNotEmpty) (Term.publisher.text, book.publisher),
      (Term.addedOn.text, formatDate(book.added)),
      if (book.lastRead > 0) (Term.lastRead.text, formatDate(book.lastRead)),
      (Term.progress.text, formatPercent(book.progress, digits: 1)),
    ];
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              width: 96,
              height: 139,
              decoration: const BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Color(0x590A0E18),
                    blurRadius: 22,
                    offset: Offset(0, 14),
                    spreadRadius: -8,
                  ),
                ],
              ),
              child: CoverArt(book: book, number: _number),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: renaming
                    ? Column(
                        key: const ValueKey('rename'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 50,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.centerLeft,
                            decoration: BoxDecoration(
                              color: palette.fill,
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(color: palette.accent, width: 1.4),
                            ),
                            child: LineInput(
                              controller: _title,
                              hint: book.originalTitle,
                              maxLength: 200,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                              onSubmitted: (_) => _rename(),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            Term.titleHint.text,
                            style: Type.small.copyWith(color: palette.text3),
                          ),
                        ],
                      )
                    : Column(
                        key: const ValueKey('title'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Flexible(
                                child: Text(
                                  book.title,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: Type.title.copyWith(fontSize: 20),
                                ),
                              ),
                              RoundButton(
                                icon: Glyph.edit,
                                label: Term.editTitle.text,
                                size: 32,
                                iconSize: 16,
                                bare: true,
                                color: palette.text2,
                                onTap: () => setState(() {
                                  _title.text = book.title;
                                  _title.selection = TextSelection.collapsed(
                                    offset: book.title.length,
                                  );
                                  _mode = _BookMode.rename;
                                }),
                              ),
                            ],
                          ),
                          if (book.author.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                book.author,
                                style: TextStyle(fontSize: 14, color: palette.text2),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (!renaming)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            decoration: BoxDecoration(color: palette.fill, borderRadius: BorderRadius.circular(18)),
            child: Column(
              children: [
                for (final (index, (name, value)) in details.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 10.5),
                    decoration: BoxDecoration(
                      border: index == 0
                          ? null
                          : Border(top: BorderSide(color: palette.line, width: 0.8)),
                    ),
                    child: Row(
                      children: [
                        Text(name, style: TextStyle(fontSize: 14, color: palette.text2)),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            value,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: Type.numbers.copyWith(fontSize: 14, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _mode == _BookMode.confirm
              ? Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Text(
                    Term.deleteAsk.text,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: palette.text2),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 18),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: Row(
            key: ValueKey(_mode),
            children: [
              Expanded(
                child: PillButton(
                  text: _mode == _BookMode.view ? Term.delete.text : Term.cancel.text,
                  icon: _mode == _BookMode.view ? Glyph.trash : null,
                  kind: _mode == _BookMode.view ? ButtonKind.quietDanger : ButtonKind.plain,
                  onTap: () => setState(
                    () => _mode = _mode == _BookMode.view ? _BookMode.confirm : _BookMode.view,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: switch (_mode) {
                  _BookMode.view => PillButton(
                    text: book.progress > 0 ? Term.continueReading.text : Term.startReading.text,
                    icon: Glyph.open,
                    onTap: () => widget.onOpen(book),
                  ),
                  _BookMode.rename => PillButton(
                    text: Term.save.text,
                    icon: Glyph.check,
                    kind: ButtonKind.accent,
                    onTap: _rename,
                  ),
                  _BookMode.confirm => PillButton(
                    text: Term.delete.text,
                    icon: Glyph.trash,
                    kind: ButtonKind.danger,
                    onTap: () => widget.onDelete(book),
                  ),
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
