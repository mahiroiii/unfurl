import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../data/book.dart';

/// Pictures of covers, decoded as they are first needed.
class CoverImages extends ChangeNotifier {
  CoverImages._();

  static final instance = CoverImages._();

  /// Where covers are stored; set once at the start.
  String Function(String id)? locate;

  final _images = <String, ui.Image?>{};
  final _loading = <String>{};

  static String _key(Book book) => '${book.id}/${book.coverVersion}';

  /// The picture on a book, or null while it loads or if there is none.
  ui.Image? of(Book book) {
    if (!book.hasCover) return null;
    final key = _key(book);
    if (_images.containsKey(key)) {
      // Keep the most recently used at the end.
      final image = _images.remove(key);
      _images[key] = image;
      return image;
    }
    if (_loading.add(key)) _load(book, key);
    return null;
  }

  Future<void> _load(Book book, String key) async {
    ui.Image? image;
    try {
      final bytes = await File(locate!(book.id)).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetHeight: 760);
      image = (await codec.getNextFrame()).image;
      codec.dispose();
    } on Exception {
      image = null;
    }
    _loading.remove(key);
    _images[key] = image;
    while (_images.length > 80) {
      _images.remove(_images.keys.first);
    }
    notifyListeners();
  }
}
