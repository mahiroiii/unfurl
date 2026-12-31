import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'data/book.dart';
import 'data/importer.dart';
import 'data/library.dart';
import 'data/migration.dart';
import 'data/settings.dart';
import 'engine.dart';
import 'look/backdrop.dart';
import 'look/icon.dart';
import 'look/motion.dart';
import 'look/palette.dart';
import 'look/scene.dart';
import 'look/strings.dart';
import 'look/type.dart';
import 'native.dart';
import 'reader/reader_layer.dart';
import 'shelf/book_faces.dart';
import 'shelf/empty.dart';
import 'shelf/geometry.dart';
import 'shelf/grid.dart';
import 'shelf/import_sheet.dart';
import 'shelf/moving.dart';
import 'shelf/panel.dart';
import 'shelf/sheets.dart';
import 'shelf/shelf_painter.dart';
import 'shelf/stage.dart';
import 'ui/back.dart';
import 'ui/controls.dart';
import 'ui/line_input.dart';
import 'ui/toast.dart';

enum Phase { shelf, opening, reading, closing }

/// Everything the app keeps, made once at the start.
class Services {
  Services({
    required this.library,
    required this.settings,
    required this.engine,
    required this.migration,
    required this.importer,
    required this.version,
    required this.cache,
    required this.move,
  });

  final Library library;
  final Settings settings;
  final Engine engine;
  final Migration migration;
  final Importer importer;
  final String version;
  final String cache;

  /// Whether version 2's library is waiting to be moved.
  final bool move;
}

class UnfurlApp extends StatelessWidget {
  const UnfurlApp({super.key, required this.services});

  final Services services;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Unfurl',
    color: const Color(0xFFD15B40),
    debugShowCheckedModeBanner: false,
    supportedLocales: const [Locale('en'), Locale('zh')],
    builder: (context, _) => MediaQuery.withNoTextScaling(
      child: DefaultTextStyle(
        style: Type.base,
        child: Reveal(child: Home(services: services)),
      ),
    ),
  );
}

class Home extends StatefulWidget {
  const Home({super.key, required this.services});

  final Services services;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with TickerProviderStateMixin, WidgetsBindingObserver {
  Library get _library => widget.services.library;
  Settings get _settings => widget.services.settings;
  Engine get _engine => widget.services.engine;

  /// How far the opening book is open, and how solid the shelf still lies
  /// over its page.
  late final _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1080),
    reverseDuration: const Duration(milliseconds: 900),
  );
  late final _veil = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 260),
  );
  final _shift = ValueNotifier<double>(0);
  final _faces = BookFaces();
  final _query = TextEditingController();

  Phase _phase = Phase.shelf;
  bool _revealed = false;
  late bool _moving = widget.services.move;
  bool _searching = false;
  bool _sheet = false;
  bool _importSheet = false;
  String? _detail;
  String? _focus;
  String? _reading;
  Rect? _cell;
  ui.Image? _picture;
  double _floor = 0.6;
  List<String> _order = [];
  String? _sortedBy;
  Timer? _spin;
  bool _slow = false;
  Timer? _saving;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _library.addListener(_onLibrary);
    _settings.addListener(_onSettings);
    _engine.addListener(_onEngine);
    _engine.place.addListener(_savePlace);
    _sort();
    _focus = _order.firstOrNull;
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _library.removeListener(_onLibrary);
    _settings.removeListener(_onSettings);
    _engine.removeListener(_onEngine);
    _engine.place.removeListener(_savePlace);
    _open.dispose();
    _veil.dispose();
    _shift.dispose();
    _faces.dispose();
    _query.dispose();
    _spin?.cancel();
    _saving?.cancel();
    super.dispose();
  }

  Future<void> _begin() async {
    _applyWindow();
    if (_moving) {
      if (!await widget.services.migration.run() || !mounted) return;
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      setState(() {
        _moving = false;
        _sort();
        _focus = _order.firstOrNull;
      });
      _applyWindow();
    } else {
      // The old library goes once the new one has proved sound; with a book
      // open already, that can wait for another day.
      final migration = widget.services.migration;
      if (await migration.canErase() && mounted) await _engine.reserve(migration.erase);
      if (!mounted) return;
    }
    await _engine.start();
    unawaited(_inspectPending());
  }

  // ----------------------------------------------------------------- state

  Scene get _scene {
    final system = WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final dark = _settings.resolve(system) == Brightness.dark;
    return sceneById(dark ? _settings.darkScene : _settings.lightScene, dark: dark);
  }

  void _applyWindow() {
    if (_phase == Phase.opening || _phase == Phase.reading) return;
    final scene = _scene;
    Native.instance.window(color: scene.window, dark: scene.dark, launch: true);
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {});
    _applyWindow();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => setState(refreshLanguage);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _keepPlace();
      _library.flush();
      _settings.flush();
    }
  }

  void _onSettings() {
    if (_sortedBy != _settings.sort) _sort();
    _applyWindow();
    _engine.applyStyle();
    setState(() {});
  }

  void _onLibrary() {
    final ids = _library.books.map((book) => book.id).toSet();
    if (ids.length != _order.length || !_order.every(ids.contains)) {
      final gone = _order.where((id) => !ids.contains(id)).toList();
      final index = _order.indexOf(_focus ?? '');
      if (ids.length > _order.length - gone.length) {
        _sort();
      } else {
        _order = [..._order.where(ids.contains)];
      }
      if (!ids.contains(_focus)) {
        _focus = _order.isEmpty ? null : _order[index.clamp(0, _order.length - 1)];
      }
    }
    setState(() {});
  }

  void _sort() {
    _sortedBy = _settings.sort;
    final books = _library.books.toList();
    switch (_sortedBy) {
      case 'title':
        books.sort((a, b) => compareTitles(a.title, b.title));
      case 'added':
        books.sort((a, b) => b.added.compareTo(a.added));
      default:
        books.sort((a, b) => b.recency.compareTo(a.recency));
    }
    _order = [for (final book in books) book.id];
  }

  /// Numbers in the order books were added, which they keep as others come.
  Map<String, int> get _numbers {
    final books = _library.books.toList()
      ..sort((a, b) {
        final order = a.added.compareTo(b.added);
        return order != 0 ? order : a.id.compareTo(b.id);
      });
    return {for (final (index, book) in books.indexed) book.id: index + 1};
  }

  List<Book> get _shown {
    final needle = _query.text.trim().toLowerCase();
    return [
      for (final id in _order)
        if (_library[id] case final book?)
          if (needle.isEmpty ||
              [
                book.title,
                book.originalTitle,
                book.author,
                book.name,
              ].any((text) => text.toLowerCase().contains(needle)))
            book,
    ];
  }

  // ------------------------------------------------------------- importing

  Importer get _importer => widget.services.importer;

  void _openImport() {
    setState(() => _importSheet = true);
    if (_importer.folders.isNotEmpty) _importer.scan();
  }

  Future<void> _pickFiles() async {
    final files = await Native.instance.pick(multiple: true);
    if (files.isNotEmpty) await _import(files);
  }

  Future<void> _import(List<PickedFile> files) async {
    if (!mounted || _importer.importing) return;
    setState(() => _importSheet = false);
    final toasts = Toasts.instance;
    final result = await _importer.import(
      files,
      (index, file) => toasts.show(
        Term.importing({'a': index + 1, 'b': files.length}),
        id: 'import',
        icon: Glyph.upload,
        detail: file.name,
        duration: null,
      ),
    );
    final skipped = result.known > 0 ? Term.importedSkipped({'n': result.known}) : null;
    if (result.added > 0) {
      Native.instance.haptic('stamp');
      toasts.show(
        Term.imported({'n': result.added}),
        id: 'import',
        icon: Glyph.check,
        detail: skipped,
        duration: const Duration(milliseconds: 3200),
      );
    } else {
      toasts.show(
        result.failed > 0
            ? Term.importFailed.text
            : result.known > 1
            ? Term.allKnown({'n': result.known})
            : result.known > 0
            ? Term.already.text
            : Term.unsupported.text,
        id: 'import',
      );
    }
    if (!mounted) return;
    if (result.last case final last? when _phase == Phase.shelf) setState(() => _focus = last);
    unawaited(_inspectPending());
  }

  Future<void> _inspect(Book book) async {
    try {
      await _library.describe(book, await _engine.inspect(book));
    } on Object {
      // It keeps the name of its file; the next launch tries again.
    }
  }

  bool _inspecting = false;

  /// Books whose metadata is still missing are read one at a time, while
  /// nothing else is going on.
  Future<void> _inspectPending() async {
    if (_inspecting) return;
    _inspecting = true;
    final tried = <String>{};
    while (mounted) {
      final book = _library.books
          .where((book) => !book.inspected && !tried.contains(book.id))
          .firstOrNull;
      if (book == null) break;
      if (_phase != Phase.shelf) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        continue;
      }
      tried.add(book.id);
      await _inspect(book);
    }
    _inspecting = false;
  }

  // --------------------------------------------------------------- reading

  String _pictureFile(String id) => '${widget.services.cache}/pages/$id.jpg';

  /// The picture of the page a book was left on, if it would open there and
  /// look the same.
  Future<ui.Image?> _keptPicture(Book book, Size screen) async {
    final page = book.page;
    if (page == null || page['look'] != _engine.look(screen)) return null;
    try {
      final bytes = await File(_pictureFile(book.id)).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      return image;
    } on Exception {
      return null;
    }
  }

  void _setPicture(ui.Image? picture) {
    final old = _picture;
    _picture = picture;
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  Future<void> _openBook(Book book, [Rect? cell]) async {
    if (_phase != Phase.shelf) return;
    _phase = Phase.opening;
    final screen = MediaQuery.sizeOf(context);
    final theme = _settings.pageTheme;
    Native.instance.haptic('press');
    final picture = await _keptPicture(book, screen);
    if (!mounted) return;
    setState(() {
      _detail = null;
      _focus = book.id;
      _reading = book.id;
      _cell = cell;
      _revealed = false;
      _slow = false;
      _setPicture(picture);
    });
    Native.instance
      ..engineView(visible: true, touch: false, paper: theme.paper)
      ..window(color: theme.paper, dark: theme.dark);
    // The page is laid out below while the book opens above it.
    unawaited(_engine.open(book, screen));
    await _open.animateTo(1, curve: const Cubic(0.5, 0.04, 0.24, 1));
    if (!mounted || _phase != Phase.opening) return;
    setState(() => _phase = Phase.reading);
    _spin = Timer(const Duration(milliseconds: 1100), () => setState(() => _slow = true));
    _onEngine();
  }

  void _onEngine() {
    if (_phase != Phase.reading || _revealed) return;
    if (_engine.state == EngineState.ready) {
      _spin?.cancel();
      setState(() {
        _revealed = true;
        _slow = false;
      });
      _veil.animateTo(0, curve: Curves.easeOut);
    } else if (_engine.state == EngineState.failed) {
      _spin?.cancel();
      setState(() => _slow = false);
    }
  }

  void _savePlace() {
    if (_phase != Phase.reading || !_revealed) return;
    _saving ??= Timer(const Duration(milliseconds: 1500), _keepPlace);
  }

  void _keepPlace([Map<String, Object?> extra = const {}]) {
    _saving?.cancel();
    _saving = null;
    final id = _reading;
    if (id == null || !_revealed) return;
    final place = _engine.place.value;
    if (place.position == null) return;
    _library.update(id, {
      'position': place.position,
      'progress': place.progress,
      'chapter': place.chapter,
      'lastRead': DateTime.now().millisecondsSinceEpoch,
      ...extra,
    });
  }

  Future<void> _closeBook() async {
    if (_phase != Phase.reading) return;
    final id = _reading!;
    final screen = MediaQuery.sizeOf(context);
    _spin?.cancel();
    setState(() {
      _phase = Phase.closing;
      _slow = false;
    });
    if (_revealed) {
      final wasImmersive = _settings.immersive;
      // Bars and sheets leave before the picture is taken.
      if (!wasImmersive) await Future<void>.delayed(const Duration(milliseconds: 60));
      final shot = await Native.instance
          .engineSnapshot(path: _pictureFile(id))
          .timeout(const Duration(milliseconds: 900), onTimeout: () => null);
      if (shot != null) {
        final decoded = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          shot.pixels,
          shot.width,
          shot.height,
          ui.PixelFormat.rgba8888,
          decoded.complete,
        );
        _setPicture(await decoded.future);
        _keepPlace({
          'page': {'look': _engine.look(screen)},
        });
      } else {
        _setPicture(null);
        _keepPlace({'page': null});
      }
    }
    if (!mounted) return;
    // The shelf's layer returns, showing exactly what the page showed.
    setState(() => _veil.value = 1);
    await WidgetsBinding.instance.endOfFrame;
    _applyWindow();
    Native.instance.engineView(visible: false, touch: false);
    _engine.close();
    await _open.animateBack(0, curve: const Cubic(0.42, 0, 0.2, 1));
    if (!mounted) return;
    setState(() {
      _phase = Phase.shelf;
      _reading = null;
      _cell = null;
      _setPicture(null);
    });
    _applyWindow();
  }

  // ------------------------------------------------------------------ view

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    final books = _shown;
    final numbers = _numbers;
    final reading = _library[_reading];
    final screen = MediaQuery.sizeOf(context);
    final theme = _settings.pageTheme;
    final page = FirstPage(paper: theme.paper, ink: theme.ink, picture: _picture);
    final idle = _phase == Phase.shelf;
    final focused = books.where((book) => book.id == _focus).firstOrNull ?? books.firstOrNull;
    final flat = !_settings.shelf3D;

    final shelf = AnimatedBuilder(
      animation: _veil,
      builder: (context, child) =>
          _veil.value == 0 ? const SizedBox.shrink() : Opacity(opacity: _veil.value, child: child),
      child: PaletteScope(
        palette: scene.palette,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: scene.window),
            Backdrop(
              scene: scene,
              shift: _shift,
              floor: _floor,
              moving: _settings.ambient && _phase != Phase.reading,
            ),
            if (_moving)
              MovingView(migration: widget.services.migration, onRetry: _begin)
            else ...[
              if (_library.loaded && _library.length == 0) EmptyShelf(onImport: _openImport),
              if (_library.length > 0 && books.isEmpty)
                Center(
                  child: Text(Term.noMatch.text, style: TextStyle(color: scene.palette.text2)),
                ),
              if (books.isNotEmpty)
                flat
                    ? AnimatedBuilder(
                        animation: _open,
                        builder: (context, child) =>
                            Opacity(opacity: 1 - (_open.value / 0.4).clamp(0.0, 1.0), child: child),
                        child: IgnorePointer(
                          ignoring: !idle,
                          child: ShelfGrid(
                            books: books,
                            numbers: numbers,
                            hiddenId: _reading,
                            shift: _shift,
                            onOpen: _openBook,
                            onMore: (book) => setState(() => _detail = book.id),
                          ),
                        ),
                      )
                    : ShelfStage(
                        books: books,
                        numbers: numbers,
                        scene: scene,
                        tinted: _settings.tintedSpines,
                        focusId: _focus,
                        onFocus: (id) => setState(() => _focus = id),
                        onOpen: _openBook,
                        onMore: (book) => setState(() => _detail = book.id),
                        opening: _open,
                        openingId: _reading,
                        page: page,
                        enabled: idle,
                        shift: _shift,
                        onFloor: (floor) {
                          if ((_floor - floor).abs() > 0.001) setState(() => _floor = floor);
                        },
                      ),
              AnimatedBuilder(
                animation: _open,
                builder: (context, child) {
                  final away = Curves.easeOut.transform((_open.value / 0.3).clamp(0.0, 1.0));
                  return IgnorePointer(
                    ignoring: !idle,
                    child: Opacity(
                      opacity: 1 - away,
                      child: Transform.translate(offset: Offset(0, 18 * away), child: child),
                    ),
                  );
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (focused != null && !flat)
                      PanelPlace(
                        child: Appear(
                          delay: const Duration(milliseconds: 420),
                          child: BookPanel(
                            book: focused,
                            number: numbers[focused.id] ?? 1,
                            position: books.indexOf(focused),
                            onOpen: _openBook,
                            onMore: (book) => setState(() => _detail = book.id),
                          ),
                        ),
                      ),
                    Align(alignment: Alignment.topCenter, child: _header(scene)),
                  ],
                ),
              ),
              if (flat && reading != null && _cell != null)
                IgnorePointer(
                  child: CustomPaint(
                    painter: ShelfPainter(
                      geometry: ShelfGeometry(screen, Native.instance.insets.value, [reading]),
                      books: [reading],
                      numbers: numbers,
                      faces: _faces,
                      scene: scene,
                      tinted: _settings.tintedSpines,
                      pixels: MediaQuery.devicePixelRatioOf(context),
                      offset: const AlwaysStoppedAnimation(0),
                      lean: const AlwaysStoppedAnimation(0),
                      opening: _open,
                      openingId: _reading,
                      openingFrom: ShelfGeometry(screen, Native.instance.insets.value, [reading])
                          .flat(
                            _cell!,
                            ShelfGeometry(screen, Native.instance.insets.value, [reading]).sizes[0],
                          ),
                      entrance: const AlwaysStoppedAnimation(1),
                      page: page,
                      covers: _open,
                    ),
                  ),
                ),
              if (_slow || (_phase == Phase.reading && _engine.state == EngineState.failed))
                _waiting(theme),
              LibrarySheet(
                open: _sheet,
                onClose: () => setState(() => _sheet = false),
                settings: _settings,
                scene: scene,
                version: widget.services.version,
              ),
              ImportSheet(
                open: _importSheet,
                onClose: () => setState(() => _importSheet = false),
                importer: _importer,
                onPick: _pickFiles,
                onImport: () => _import([
                  for (final candidate in _importer.found)
                    if (candidate.chosen) candidate.file,
                ]),
              ),
              BookSheet(
                book: _library[_detail],
                number: numbers[_detail] ?? 1,
                onClose: () => setState(() => _detail = null),
                onOpen: (book) => _openBook(book, flat ? _middle(screen) : null),
                onRename: _library.rename,
                onDelete: (book) {
                  setState(() => _detail = null);
                  _library.remove(book.id);
                },
              ),
            ],
          ],
        ),
      ),
    );

    return PaletteScope(
      palette: _revealed && _phase == Phase.reading ? Palette.page(theme) : scene.palette,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(ignoring: _revealed && _phase == Phase.reading, child: shelf),
          if (reading != null && (_phase == Phase.reading || _phase == Phase.closing))
            ReaderLayer(
              key: ValueKey(reading.id),
              book: reading,
              number: numbers[reading.id] ?? 1,
              engine: _engine,
              library: _library,
              settings: _settings,
              active: _revealed && _phase == Phase.reading,
              onClose: _closeBook,
            ),
          ToastLayer(bottom: _phase == Phase.reading || flat || isWide(screen) ? 34 : 118),
        ],
      ),
    );
  }

  /// Where a book opens from when its cover in the grid may be off screen.
  Rect _middle(Size screen) => Rect.fromCenter(
    center: screen.center(Offset.zero),
    width: screen.shortestSide * 0.3,
    height: screen.shortestSide * 0.3 / 0.69,
  );

  Widget _waiting(PageTheme theme) {
    final failed = _engine.state == EngineState.failed;
    return Align(
      alignment: const Alignment(0, 0.72),
      child: failed
          ? BackHandler(
              onBack: _closeBook,
              child: PaletteScope(
                palette: Palette.page(theme),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(Term.couldNotOpen.text),
                    const SizedBox(height: 14),
                    PillButton(
                      text: Term.back.text,
                      icon: Glyph.back,
                      kind: ButtonKind.plain,
                      onTap: _closeBook,
                    ),
                  ],
                ),
              ),
            )
          : _Spinner(color: theme.ink),
    );
  }

  Widget _header(Scene scene) {
    final palette = scene.palette;
    return ValueListenableBuilder(
      valueListenable: Native.instance.insets,
      builder: (context, insets, child) => Padding(
        padding: EdgeInsets.fromLTRB(insets.left + 22, insets.top + 14, insets.right + 18, 0),
        child: child,
      ),
      child: BackHandler(
        active: _searching && _phase == Phase.shelf,
        onBack: _closeSearch,
        child: SizedBox(
          height: 52,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: Offset(child.key == const ValueKey('search') ? 0.14 : -0.08, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: _searching
                ? Container(
                    key: const ValueKey('search'),
                    height: 48,
                    padding: const EdgeInsets.only(left: 16, right: 3),
                    decoration: BoxDecoration(
                      color: palette.sheet.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: palette.line),
                    ),
                    child: Row(
                      children: [
                        LineIcon(Glyph.search, size: 18, color: palette.text2),
                        const SizedBox(width: 10),
                        Expanded(
                          child: LineInput(
                            controller: _query,
                            hint: Term.searchHint.text,
                            action: TextInputAction.search,
                            style: const TextStyle(fontSize: 16),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        RoundButton(
                          icon: Glyph.close,
                          label: Term.close.text,
                          size: 42,
                          iconSize: 18,
                          bare: true,
                          onTap: _closeSearch,
                        ),
                      ],
                    ),
                  )
                : Row(
                    key: const ValueKey('title'),
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _moving ? Term.moving.text : Term.library.text,
                              style: Type.title.copyWith(fontSize: 28, height: 1.1),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              Term.bookCount({'n': _library.length}),
                              style: Type.small
                                  .merge(Type.numbers)
                                  .copyWith(fontWeight: FontWeight.w500, color: palette.text2),
                            ),
                          ],
                        ),
                      ),
                      if (_library.length > 0) ...[
                        RoundButton(
                          icon: Glyph.search,
                          label: Term.search.text,
                          onTap: () => setState(() => _searching = true),
                        ),
                        const SizedBox(width: 9),
                      ],
                      RoundButton(
                        icon: Glyph.palette,
                        label: Term.settings.text,
                        onTap: () => setState(() => _sheet = true),
                      ),
                      const SizedBox(width: 9),
                      RoundButton(
                        icon: Glyph.plus,
                        label: Term.importBooks.text,
                        filled: true,
                        iconSize: 22,
                        onTap: _openImport,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  void _closeSearch() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searching = false;
      _query.clear();
    });
  }
}

/// Orders titles the way a reader expects: "第2卷" before "第10卷".
int compareTitles(String a, String b) {
  final pieces = RegExp(r'\d+|\D+');
  final left = pieces.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final right = pieces.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < left.length && i < right.length; i++) {
    final x = BigInt.tryParse(left[i]);
    final y = BigInt.tryParse(right[i]);
    final order = x != null && y != null ? x.compareTo(y) : left[i].compareTo(right[i]);
    if (order != 0) return order;
  }
  return left.length.compareTo(right.length);
}

class _Spinner extends StatefulWidget {
  const _Spinner({required this.color});

  final Color color;

  @override
  State<_Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<_Spinner> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Appear(
    child: RotationTransition(
      turns: _turn,
      child: CustomPaint(size: const Size.square(26), painter: _ArcPainter(widget.color)),
    ),
  );
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    final area = (Offset.zero & size).deflate(2);
    canvas.drawOval(area, paint..color = color.withValues(alpha: 0.16));
    canvas.drawArc(area, 0, 1.7, false, paint..color = color.withValues(alpha: 0.72));
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.color != color;
}
