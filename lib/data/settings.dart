import 'dart:async';
import 'dart:ui' show Color, Brightness;

import 'package:flutter/foundation.dart';

import '../look/strings.dart';
import 'store.dart';

/// A colour scheme for the page.
class PageTheme {
  const PageTheme(this.id, this.name, this.paper, this.ink, this.sub, {this.dark = false});

  final String id;
  final Term name;
  final Color paper;
  final Color ink;
  final Color sub;
  final bool dark;
}

const pageThemes = [
  PageTheme('paper', Term.paper, Color(0xFFFBFAF6), Color(0xFF2B2A27), Color(0xFF8D8A83)),
  PageTheme('cream', Term.cream, Color(0xFFF4EBD9), Color(0xFF4A3927), Color(0xFF9C8A70)),
  PageTheme('mint', Term.mint, Color(0xFFE0ECDF), Color(0xFF2D3D31), Color(0xFF7C8F7E)),
  PageTheme('mist', Term.mist, Color(0xFFE5E9EF), Color(0xFF29313B), Color(0xFF85909D)),
  PageTheme('petal', Term.petal, Color(0xFFFAEBEC), Color(0xFF4B2F36), Color(0xFFA98790)),
  PageTheme('dusk', Term.dusk, Color(0xFF232428), Color(0xFFC9C6BF), Color(0xFF7C7A75), dark: true),
  PageTheme(
    'indigo',
    Term.indigo,
    Color(0xFF161C2E),
    Color(0xFFBEC7DE),
    Color(0xFF68728E),
    dark: true,
  ),
  PageTheme('pine', Term.pine, Color(0xFF16211C), Color(0xFFB9CBBE), Color(0xFF667A6D), dark: true),
  PageTheme(
    'umber',
    Term.umber,
    Color(0xFF251C16),
    Color(0xFFD3C2AE),
    Color(0xFF85745F),
    dark: true,
  ),
  PageTheme(
    'black',
    Term.black,
    Color(0xFF000000),
    Color(0xFFA8A69F),
    Color(0xFF5E5D59),
    dark: true,
  ),
];

PageTheme pageThemeById(String id) =>
    pageThemes.firstWhere((theme) => theme.id == id, orElse: () => pageThemes.first);

/// A typeface the reader imported.
class CustomFont {
  CustomFont(this.name, this.file, this.added);

  factory CustomFont.fromJson(Map<String, Object?> json) => CustomFont(
    json['name']! as String,
    json['file']! as String,
    (json['added'] as num? ?? 0).toInt(),
  );

  final String name;
  final String file;
  final int added;

  Map<String, Object?> toJson() => {'name': name, 'file': file, 'added': added};
}

/// Everything the reader can choose. Keys and values are those of version 2,
/// so its settings carry over as they are.
class Settings extends ChangeNotifier {
  Settings(this._store);

  final JsonFile _store;
  Map<String, Object?> _values = {};
  Timer? _saving;

  static const _defaults = <String, Object?>{
    // Library
    'appearance': 'system', // system | light | dark
    'lightScene': 'paper',
    'darkScene': 'stars',
    'ambient': true,
    'shelfStyle': 'shelf', // shelf | grid
    'spineStyle': 'paper', // paper | tint
    'sort': 'recent', // recent | added | title
    // Reading
    'theme': 'paper',
    'dayTheme': 'paper', // remembered by the day and night switch
    'nightTheme': 'dusk',
    'fontSize': 19,
    'lineHeight': 1.8,
    'letterSpacing': 0,
    'paraSpacing': 6,
    'margin': 26,
    'fontFamily': 'default', // default | serif | sans | custom:<name>
    'justify': true,
    'indent': true,
    'bold': false,
    'animation': 'mimical', // none | sliding | overlay | mimical
    'readerMode': 'paged', // paged | scroll
    'volumeKeys': true,
    'keepAwake': true,
    'immersive': true,
  };

  Future<void> load() async {
    final stored = await _store.read();
    if (stored is Map) replace(stored.cast<String, Object?>(), save: false);
  }

  /// Takes over stored values, ignoring what does not fit.
  void replace(Map<String, Object?> stored, {bool save = true}) {
    _values = {
      for (final MapEntry(:key, :value) in _defaults.entries)
        if (stored[key] case final Object kept
            when (kept is num && value is num) || kept.runtimeType == value.runtimeType)
          key: kept,
    };
    notifyListeners();
    if (save) _save();
  }

  void set(Map<String, Object?> patch) {
    _values = {..._values, ...patch};
    notifyListeners();
    _save();
  }

  void _save() {
    _saving?.cancel();
    _saving = Timer(const Duration(milliseconds: 300), flush);
  }

  Future<void> flush() {
    _saving?.cancel();
    return _store.write(_values);
  }

  T _get<T>(String key) => (_values[key] ?? _defaults[key]) as T;
  double _number(String key) => _get<num>(key).toDouble();

  String get appearance => _get('appearance');
  String get lightScene => _get('lightScene');
  String get darkScene => _get('darkScene');
  bool get ambient => _get('ambient');
  bool get shelf3D => _get<String>('shelfStyle') != 'grid';
  bool get tintedSpines => _get<String>('spineStyle') == 'tint';
  String get sort => _get('sort');

  Brightness resolve(Brightness system) => switch (appearance) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => system,
  };

  PageTheme get pageTheme => pageThemeById(_get('theme'));
  String get dayTheme => _get('dayTheme');
  String get nightTheme => _get('nightTheme');
  int get fontSize => _number('fontSize').round();
  double get lineHeight => _number('lineHeight');
  double get letterSpacing => _number('letterSpacing');
  double get paraSpacing => _number('paraSpacing');
  double get margin => _number('margin');
  String get fontFamily => _get('fontFamily');
  bool get justify => _get('justify');
  bool get indent => _get('indent');
  bool get bold => _get('bold');
  String get animation => _get('animation');
  bool get scrolling => _get<String>('readerMode') == 'scroll';
  bool get volumeKeys => _get('volumeKeys');
  bool get keepAwake => _get('keepAwake');
  bool get immersive => _get('immersive');

  void choosePageTheme(PageTheme theme) =>
      set({'theme': theme.id, theme.dark ? 'nightTheme' : 'dayTheme': theme.id});

  void toggleNight() => set({'theme': pageTheme.dark ? dayTheme : nightTheme});
}
