import 'dart:async';

import 'package:flutter/foundation.dart';

import '../native.dart';
import 'book.dart';
import 'library.dart';
import 'store.dart';

typedef Folder = ({String uri, String name});

/// A file in one of the reader's folders that is not on the shelf.
class Candidate {
  Candidate(this.file, this.format, {this.removed = false}) : chosen = !removed;

  final PickedFile file;
  final String format;

  /// Whether it was on the shelf before and taken off it.
  final bool removed;
  bool chosen;
}

typedef ImportResult = ({int added, int known, int unsupported, int failed, String? last});

/// Brings books onto the shelf: picked files, or everything new in the folders
/// the reader has shared. Books already here are recognised by their contents,
/// under whatever name. What a file turned out to be is remembered, so later
/// scans need not read it again.
class Importer extends ChangeNotifier {
  Importer(this.library, this._store);

  final Library library;
  final JsonFile _store;

  List<Folder> folders = [];

  /// Files seen before, as "document|size|modified", and the ids of their books.
  Map<String, String> _seen = {};

  /// Ids of the books that are or were on the shelf.
  Set<String> _shelved = {};

  bool scanning = false;
  bool importing = false;
  List<Candidate> found = [];

  /// How many files of the last scan are on the shelf already.
  int known = 0;

  /// Folders that could not be read, such as ones that were deleted.
  Set<String> unreadable = {};
  int _scan = 0;

  /// The same document has one id, whether it was picked or found in a folder.
  static String _document(PickedFile file) => file.uri.split('/document/').last;
  static String _key(PickedFile file) => '${_document(file)}|${file.size}|${file.modified}';

  Future<void> load() async {
    final stored = await _store.read();
    if (stored is! Map) return;
    folders = [
      for (final folder in (stored['folders'] as List? ?? const []).whereType<Map>())
        (uri: folder['uri'] as String, name: folder['name'] as String),
    ];
    _seen = (stored['seen'] as Map? ?? const {}).cast<String, String>();
    _shelved = (stored['shelved'] as List? ?? const []).cast<String>().toSet();
  }

  void _save() => unawaited(
    _store.write({
      'folders': [
        for (final folder in folders) {'uri': folder.uri, 'name': folder.name},
      ],
      'seen': _seen,
      'shelved': [..._shelved],
    }),
  );

  Future<bool> addFolder() async {
    final folder = await Native.instance.pickFolder();
    if (folder == null) return false;
    if (!folders.any((other) => other.uri == folder.uri)) folders = [...folders, folder];
    _save();
    notifyListeners();
    unawaited(scan());
    return true;
  }

  void removeFolder(Folder folder) {
    folders = [...folders.where((other) => other.uri != folder.uri)];
    unawaited(Native.instance.forgetFolder(folder.uri));
    _save();
    notifyListeners();
    unawaited(scan());
  }

  /// Looks through the folders for books that are not on the shelf.
  Future<void> scan() async {
    final id = ++_scan;
    scanning = true;
    notifyListeners();
    final extensions = [for (final format in bookFormats) format.toLowerCase()];
    final files = <String, PickedFile>{};
    final failed = <String>{};
    for (final folder in folders) {
      try {
        for (final file in await Native.instance.scanFolder(folder.uri, extensions)) {
          // The same file may lie in two of the folders.
          files.putIfAbsent(_document(file), () => file);
        }
      } on Exception {
        failed.add(folder.uri);
      }
      if (id != _scan) return;
    }
    _shelved.addAll(library.books.map((book) => book.id));
    final candidates = <Candidate>[];
    var skipped = 0;
    final onShelf = {for (final book in library.books) '${book.name}|${book.size}'};
    for (final file in files.values) {
      final format = formatOf(file.name);
      if (format == null) continue;
      var book = _seen[_key(file)];
      if (book == null && onShelf.contains('${file.name}|${file.size}')) {
        // Most likely the same book; its contents decide.
        try {
          book = _seen[_key(file)] = await Native.instance.hashDocument(file.uri);
        } on Exception {
          book = null;
        }
        if (id != _scan) return;
      }
      if (book != null && library[book] != null) {
        skipped++;
      } else {
        candidates.add(Candidate(file, format, removed: _shelved.contains(book)));
      }
    }
    candidates.sort((a, b) {
      if (a.removed != b.removed) return a.removed ? 1 : -1;
      return b.file.modified.compareTo(a.file.modified);
    });
    found = candidates;
    known = skipped;
    unreadable = failed;
    scanning = false;
    _save();
    notifyListeners();
  }

  void choose(Candidate candidate, bool chosen) {
    candidate.chosen = chosen;
    notifyListeners();
  }

  void chooseAll(bool chosen) {
    for (final candidate in found) {
      candidate.chosen = chosen;
    }
    notifyListeners();
  }

  /// Imports files one after another; [onProgress] is told of each.
  Future<ImportResult> import(
    List<PickedFile> files,
    void Function(int index, PickedFile file) onProgress,
  ) async {
    importing = true;
    notifyListeners();
    var added = 0;
    var already = 0;
    var unsupported = 0;
    var failed = 0;
    String? last;
    for (final (index, file) in files.indexed) {
      onProgress(index, file);
      final format = formatOf(file.name);
      if (format == null) {
        unsupported++;
        continue;
      }
      try {
        final (:book, :isNew) = await library.add(file, format);
        _seen[_key(file)] = book.id;
        _shelved.add(book.id);
        last = book.id;
        isNew ? added++ : already++;
      } on Exception {
        failed++;
      }
    }
    found = [
      ...found.where((candidate) => library[_seen[_key(candidate.file)]] == null),
    ];
    importing = false;
    _save();
    notifyListeners();
    await library.flush();
    return (added: added, known: already, unsupported: unsupported, failed: failed, last: last);
  }
}
