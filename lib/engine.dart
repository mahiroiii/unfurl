import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'data/book.dart';
import 'data/library.dart';
import 'data/settings.dart';
import 'native.dart';

/// An entry of the table of contents. In plain-text books it can be taken
/// back; [manual] ones were set by the reader.
class Chapter {
  Chapter(Map<String, Object?> json)
    : label = json['label'] as String? ?? '',
      level = (json['level'] as num? ?? 0).toInt(),
      manual = json['manual'] == true,
      start = (json['start'] as num?)?.toInt() ?? -1;

  final String label;
  final int level;
  final bool manual;

  /// Where it starts in a plain-text book, or -1.
  final int start;
}

/// Where the reader is.
class Place {
  const Place({
    this.chapter = '',
    this.chapterIndex = -1,
    this.page = 0,
    this.total = 0,
    this.progress = 0,
    this.position,
  });

  final String chapter;
  final int chapterIndex;
  final int page;
  final int total;
  final double progress;
  final Map<String, Object?>? position;
}

/// A stretch of plain text and the heading it would make.
class Passage {
  Passage(Map<String, Object?> json)
    : start = (json['start']! as num).toInt(),
      end = (json['end']! as num).toInt(),
      title = json['title'] as String? ?? '',
      check = json['check'] as String? ?? 'ok',
      on = json['on'] != false;

  final int start;
  final int end;
  final String title;

  /// "ok", or why it cannot be a heading: "empty" or "long".
  final String check;

  /// Whether a suggested line continues the numbering.
  final bool on;
}

/// Text selected on the page.
class Selection {
  Selection(this.text, this.box, {this.passage, this.heading});

  final String text;

  /// Where it is, in logical pixels, or null if it is off screen.
  final Rect? box;

  /// Plain-text books: what would become a heading.
  final Passage? passage;

  /// Plain-text books: the heading it touches.
  final ({int start, String title})? heading;
}

/// Lines numbered like the one just set or cancelled.
typedef Similar = ({String pattern, List<Passage> items});

enum EngineState { idle, loading, ready, failed }

/// The reading page: opens books, moves through them and reports where the
/// reader is. The page itself is web/host/host.js, below the interface.
class Engine extends ChangeNotifier {
  Engine(this.library, this.settings) {
    Native.instance.onEngineMessage = _onMessage;
    Native.instance.onEngineLost = _onLost;
  }

  final Library library;
  final Settings settings;

  EngineState state = EngineState.idle;
  Book? book;
  List<Chapter> chapters = const [];

  /// Plain-text books: headings the reader cancelled.
  List<({int start, String title})> cancelled = const [];
  Map<String, Object?>? marks;
  final ValueNotifier<Place> place = ValueNotifier(const Place());
  final ValueNotifier<Selection?> selection = ValueNotifier(null);

  /// A tap in the middle of the page, and a turn past either end.
  VoidCallback? onTap;
  void Function(int direction)? onEdge;

  Future<void>? _starting;
  Future<void>? _reserved;
  Completer<void>? _host;
  final Map<int, Completer<Object?>> _requests = {};
  int _count = 0;
  Size _screen = Size.zero;

  // -------------------------------------------------------------- messages

  /// Loads the page, if it is not there yet.
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    await _reserved;
    final host = _host = Completer<void>();
    unawaited(Native.instance.engineLoad('reader.html'));
    await host.future;
  }

  bool get started => _starting != null;

  /// Lends the view the page lives in to [action], before the page is loaded.
  /// A book opened meanwhile waits for it.
  Future<void> reserve(Future<void> Function() action) {
    if (started) return Future.value();
    return _reserved = action()
        .timeout(const Duration(seconds: 10))
        .catchError((Object error) => debugPrint('Reserved view: $error'))
        .whenComplete(() => _reserved = null);
  }

  void _onMessage(String text) {
    final message = jsonDecode(text) as Map<String, Object?>;
    final ours = message['id'] == null || message['id'] == book?.id;
    switch (message['event']) {
      case 'ready':
        if (_host case final host? when !host.isCompleted) host.complete();
      case 'reply':
        final request = _requests.remove(message['request']);
        if (message['error'] case final String error) {
          request?.completeError(StateError(error));
        } else {
          request?.complete(message['value']);
        }
      case 'opened' when ours:
        _takeContents(message);
        state = EngineState.ready;
        notifyListeners();
      case 'loading' when ours:
        state = EngineState.loading;
        selection.value = null;
        notifyListeners();
      case 'failed' when ours:
        state = EngineState.failed;
        notifyListeners();
      case 'location' when ours:
        place.value = Place(
          chapter: message['chapter'] as String? ?? '',
          chapterIndex: (message['chapterIndex'] as num? ?? -1).toInt(),
          page: (message['page'] as num? ?? 0).toInt(),
          total: (message['total'] as num? ?? 0).toInt(),
          progress: (message['percentage'] as num? ?? 0).toDouble(),
          position: (message['position'] as Map?)?.cast<String, Object?>(),
        );
      case 'selection':
        _onSelection(message);
      case 'tap':
        onTap?.call();
      case 'edge':
        onEdge?.call((message['direction']! as num).toInt());
    }
  }

  void _takeContents(Map<String, Object?> message) {
    List<Map<String, Object?>> list(String key) =>
        (message[key] as List? ?? const []).cast<Map<String, Object?>>();
    chapters = [for (final item in list('chapters')) Chapter(item)];
    cancelled = [
      for (final item in list('cancelled'))
        (start: (item['start']! as num).toInt(), title: item['title'] as String? ?? ''),
    ];
    marks = (message['marks'] as Map?)?.cast<String, Object?>();
  }

  void _onSelection(Map<String, Object?> message) {
    final text = message['text'] as String? ?? '';
    if (text.trim().isEmpty) {
      selection.value = null;
      return;
    }
    final box = message['box'] as Map<String, Object?>?;
    double side(String name) => (box![name]! as num).toDouble();
    final heading = message['heading'] as Map<String, Object?>?;
    final passage = message['passage'] as Map<String, Object?>?;
    selection.value = Selection(
      text,
      box == null ? null : Rect.fromLTRB(side('left'), side('top'), side('right'), side('bottom')),
      passage: passage == null ? null : Passage(passage),
      heading: heading == null
          ? null
          : (start: (heading['start']! as num).toInt(), title: heading['title'] as String? ?? ''),
    );
  }

  /// The WebView's process died, taking the page with it. Start again and
  /// return to the same place.
  void _onLost() {
    _host = null;
    _starting = null;
    for (final request in _requests.values) {
      request.completeError(StateError('The page was closed'));
    }
    _requests.clear();
    selection.value = null;
    final current = book;
    if (current == null) return;
    state = EngineState.loading;
    notifyListeners();
    final position = place.value.position;
    unawaited(open(position == null ? current : current.merge({'position': position}), _screen));
  }

  void _send(String command, [Map<String, Object?> data = const {}]) =>
      Native.instance.engineSend(jsonEncode({'command': command, ...data}));

  Future<Object?> _request(String command, [Map<String, Object?> data = const {}]) {
    final id = ++_count;
    final request = _requests[id] = Completer<Object?>();
    _send(command, {...data, 'request': id});
    return request.future;
  }

  // ----------------------------------------------------------------- style

  Map<String, Object?> _style() {
    final theme = settings.pageTheme;
    final insets = Native.instance.insets.value;
    String hex(Color color) =>
        '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    final family = settings.fontFamily;
    final font = family.startsWith('custom:')
        ? library.fonts.where((font) => font.name == family.substring(7)).firstOrNull
        : null;
    return {
      'bg': hex(theme.paper),
      'fg': hex(theme.ink),
      'sub': hex(theme.sub),
      'dark': theme.dark,
      'fontSize': settings.fontSize,
      'lineHeight': settings.lineHeight,
      'letterSpacing': settings.letterSpacing,
      'paraSpacing': settings.paraSpacing,
      'fontFamily': switch (family) {
        'serif' => 'serif',
        'sans' => 'sans-serif',
        _ => font == null ? '' : '"${font.name}", serif',
      },
      'font': font == null
          ? null
          : {'name': font.name, 'url': '/font/${Uri.encodeComponent(font.file)}'},
      'justify': settings.justify,
      'indent': settings.indent,
      'bold': settings.bold,
      'scroll': settings.scrolling,
      'padTop': insets.top.round() + 34,
      'padBottom': insets.bottom.round() + 34,
      'padLeft': insets.left.round() + settings.margin,
      'padRight': insets.right.round() + settings.margin,
      'accent': theme.dark ? 'rgba(232,132,102,0.42)' : 'rgba(209,91,64,0.26)',
      'clock': settings.immersive,
      'safeTop': insets.top,
      'safeBottom': insets.bottom,
    };
  }

  String get _motion => switch (settings.animation) {
    'none' => 'none',
    'sliding' => 'slide',
    'overlay' => 'cover',
    _ => curlSupported ? 'curl' : 'slide',
  };

  /// Page curls need hardware drawing that Android 9 does not have.
  bool curlSupported = true;

  /// Everything that changes how a page is drawn; a picture taken under a
  /// different look or on another screen size is not reused.
  String look(Size screen) =>
      jsonEncode([_style()..remove('clock'), screen.width.round(), screen.height.round()]);

  void applyStyle() {
    if (_host != null) _send('style', {'style': _style(), 'motion': _motion});
  }

  // ---------------------------------------------------------------- reading

  Future<void> open(Book book, Size screen) async {
    this.book = book;
    _screen = screen;
    state = EngineState.loading;
    chapters = const [];
    cancelled = const [];
    selection.value = null;
    place.value = Place(progress: book.progress, position: book.position);
    notifyListeners();
    marks = book.isText ? await library.marksOf(book.id) : null;
    await start();
    if (this.book?.id != book.id) return;
    _send('open', {
      'book': {'id': book.id, 'format': book.format, 'title': book.title},
      'position': book.position,
      'marks': marks,
      'style': _style(),
      'motion': _motion,
      'place': {'percentage': book.progress},
    });
  }

  void close() {
    book = null;
    state = EngineState.idle;
    selection.value = null;
    _send('close');
    notifyListeners();
  }

  void turn(int direction) => _send('turn', {'direction': direction});
  void jump(int index) => _send('jump', {'index': index});
  void seek(double value) => _send('seek', {'value': value});
  void stepChapter(int step) => _send('chapter', {'step': step});
  void clearSelection() => _send('clearSelection');

  /// Title, author and cover of a stored book, as far as they can be read.
  Future<Map<String, Object?>> inspect(Book book) async {
    await start();
    final meta = await _request('inspect', {'id': book.id, 'format': book.format});
    return (meta as Map?)?.cast<String, Object?>() ?? {};
  }

  // ------------------------------------------- headings of plain-text books

  Future<bool> _change(String command, Map<String, Object?> data) async {
    final id = book?.id;
    if (id == null) return false;
    final result = await _request(command, data);
    if (result is! Map || book?.id != id) return false;
    _takeContents(result.cast<String, Object?>());
    notifyListeners();
    unawaited(library.saveMarks(id, marks));
    return true;
  }

  /// Sets passages as headings and shows the page at [offset].
  Future<bool> setHeadings(List<Passage> passages, int offset) => _change('setHeadings', {
    'ranges': [
      for (final passage in passages) [passage.start, passage.end],
    ],
    'offset': offset,
  });

  /// Cancels the headings at [starts]; the page stays where it is unless an
  /// [offset] is given.
  Future<bool> dropHeadings(List<int> starts, {int? offset}) =>
      _change('dropHeadings', {'starts': starts, 'offset': ?offset});

  /// Puts back an earlier state of the headings.
  Future<bool> restoreMarks(Map<String, Object?>? marks, {int? offset}) =>
      _change('setMarks', {'marks': marks ?? const <String, Object?>{}, 'offset': ?offset});

  Future<Similar> similar(int start, {required bool cancel}) async {
    final result = await _request('similar', {'start': start, 'cancel': cancel});
    final map = (result as Map?)?.cast<String, Object?>() ?? const {};
    return (
      pattern: map['pattern'] as String? ?? '',
      items: [
        for (final item in (map['items'] as List? ?? const []))
          Passage((item as Map).cast<String, Object?>()),
      ],
    );
  }
}
