import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../native.dart';
import 'book.dart';
import 'settings.dart';
import 'store.dart';

/// The books on this device: their records in library.json, and beside it the
/// files Android keeps (see LibraryFiles.java).
class Library extends ChangeNotifier {
  Library(this.root) : _store = JsonFile('$root/library.json');

  final String root;
  final JsonFile _store;
  final Map<String, Book> _books = {};
  List<CustomFont> fonts = [];

  /// What is known about the move from version 2: { cleaned, launches }.
  Map<String, Object?>? moved;
  Timer? _saving;

  bool loaded = false;

  /// Whether there was no library file, as on the first launch of version 3.
  bool fresh = false;

  int get length => _books.length;
  Iterable<Book> get books => _books.values;
  Book? operator [](String? id) => _books[id];

  String bookFile(String id) => '$root/books/$id';
  String coverFile(String id) => '$root/covers/$id';
  String fontFile(CustomFont font) => '$root/fonts/${font.file}';
  final Map<String, JsonFile> _marks = {};
  JsonFile _marksFile(String id) => _marks[id] ??= JsonFile('$root/marks/$id.json');

  Future<void> load() async {
    final stored = await _store.read();
    if (stored is Map) {
      for (final record in (stored['books'] as List? ?? const []).whereType<Map>()) {
        final json = record.cast<String, Object?>();
        if (json['id'] is String) _books[json['id']! as String] = Book(json);
      }
      fonts = [
        for (final font in (stored['fonts'] as List? ?? const []).whereType<Map>())
          CustomFont.fromJson(font.cast<String, Object?>()),
      ];
      moved = (stored['moved'] as Map?)?.cast<String, Object?>();
    }
    fresh = stored == null;
    loaded = true;
    notifyListeners();
  }

  Future<void> flush() {
    _saving?.cancel();
    return _store.write({
      'version': 3,
      'books': [for (final book in _books.values) book.json],
      'fonts': [for (final font in fonts) font.toJson()],
      'moved': ?moved,
    });
  }

  void _save() {
    _saving?.cancel();
    _saving = Timer(const Duration(milliseconds: 400), flush);
  }

  /// Merges fields into a record. Returns null if the book is gone.
  Book? update(String id, Map<String, Object?> patch) {
    final book = _books[id]?.merge(patch);
    if (book == null) return null;
    _books[id] = book;
    notifyListeners();
    _save();
    return book;
  }

  /// Stores a picked document. A book already here keeps its record.
  Future<({Book book, bool isNew})> add(PickedFile file, String format) async {
    final stored = await Native.instance.importBook(file.uri);
    final existing = _books[stored.id];
    if (existing != null) return (book: existing, isNew: false);
    final book = Book({
      'id': stored.id,
      'name': file.name,
      'format': format,
      'size': stored.size,
      'added': DateTime.now().millisecondsSinceEpoch,
    });
    _books[book.id] = book;
    notifyListeners();
    _save();
    return (book: book, isNew: true);
  }

  /// Takes over what the reading page found in a book: its metadata and a
  /// cover as base64.
  Future<Book?> describe(Book book, Map<String, Object?> meta) async {
    String clean(String key) {
      final value = meta[key];
      final text = value is List
          ? value.join(', ')
          : value is String
          ? value
          : '';
      final line = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      return line.length > 200 ? line.substring(0, 200) : line;
    }

    final patch = <String, Object?>{
      'metaVersion': 1,
      for (final key in ['title', 'author', 'publisher', 'language', 'layout']) key: clean(key),
    };
    if (book.isText && (patch['author']! as String).isEmpty) {
      if (splitTextName(book.name) case final parts?) {
        patch['title'] = parts.title;
        patch['author'] = parts.author;
      }
    }
    if (meta['cover'] case final String cover) {
      try {
        final file = File(coverFile(book.id));
        await file.parent.create(recursive: true);
        await file.writeAsBytes(base64Decode(cover), flush: true);
        patch['hasCover'] = true;
        patch['coverVersion'] = DateTime.now().millisecondsSinceEpoch;
        patch['tint'] = meta['tint'];
        patch['coverAspect'] = meta['aspect'];
      } on Exception {
        // The app draws a cover of its own.
      }
    }
    return update(book.id, patch);
  }

  /// An empty name, or the original one, drops the reader's own.
  void rename(Book book, String title) {
    final name = title.trim();
    update(book.id, {'customTitle': name == book.originalTitle ? '' : name});
  }

  Future<void> remove(String id) async {
    _books.remove(id);
    notifyListeners();
    await flush();
    await _marksFile(id).delete();
    for (final path in [bookFile(id), coverFile(id)]) {
      try {
        await File(path).delete();
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  /// The headings a reader set or cancelled in a plain-text book.
  Future<Map<String, Object?>?> marksOf(String id) async =>
      (await _marksFile(id).read() as Map?)?.cast<String, Object?>();

  Future<void> saveMarks(String id, Map<String, Object?>? marks) {
    final empty =
        marks == null ||
        ((marks['add'] as List? ?? const []).isEmpty &&
            (marks['cut'] as List? ?? const []).isEmpty);
    return empty ? _marksFile(id).delete() : _marksFile(id).write(marks);
  }

  // ------------------------------------------------------------------- fonts

  Future<CustomFont?> addFont(PickedFile file) async {
    final match = RegExp(
      r'^(.*)\.(ttf|otf|ttc|woff2?)$',
      caseSensitive: false,
    ).firstMatch(file.name);
    if (match == null) return null;
    final name = match[1]!.replaceAll(RegExp('["\'\\\\<>;{}()/]'), '').trim();
    if (name.isEmpty) return null;
    final short = name.length > 48 ? name.substring(0, 48) : name;
    final font = CustomFont(
      short,
      '$short.${match[2]!.toLowerCase()}',
      DateTime.now().millisecondsSinceEpoch,
    );
    await Native.instance.importFont(file.uri, font.file);
    fonts = [...fonts.where((other) => other.name != short), font];
    notifyListeners();
    await flush();
    return font;
  }

  Future<Uint8List> readFont(CustomFont font) => File(fontFile(font)).readAsBytes();

  Future<void> removeFont(CustomFont font) async {
    fonts = [...fonts.where((other) => other.name != font.name)];
    notifyListeners();
    await flush();
    try {
      await File(fontFile(font)).delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  /// Takes over everything moved from version 2 and waits until it is stored.
  Future<void> adopt(List<Book> books, List<CustomFont> fonts) async {
    for (final book in books) {
      _books.putIfAbsent(book.id, () => book);
    }
    this.fonts = fonts;
    moved = {'at': DateTime.now().millisecondsSinceEpoch, 'cleaned': false};
    notifyListeners();
    await flush();
  }
}
