import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../native.dart';
import 'book.dart';
import 'library.dart';
import 'settings.dart';

enum MoveState { waiting, moving, done, needsSpace, failed }

/// Moves the library of version 2, which lived inside the WebView, into this
/// one. The page migrate.html does the reading, and Migration.java checks
/// every book against its id. The old library is left as it was; it is erased
/// on a later launch, once every book has been read back and found whole.
class Migration extends ChangeNotifier {
  Migration(this.library, this.settings);

  final Library library;
  final Settings settings;

  MoveState state = MoveState.waiting;
  double fraction = 0;
  int index = 0;
  int count = 0;
  String title = '';

  /// The storage a move needs, in bytes, when there is too little.
  int needed = 0;

  Completer<Map<String, Object?>>? _answer;
  Completer<void>? _ready;

  void _onMessage(String text) {
    final message = (jsonDecode(text) as Map).cast<String, Object?>();
    switch (message['event']) {
      case 'ready':
        if (!(_ready?.isCompleted ?? true)) _ready!.complete();
      case 'progress':
        fraction = (message['fraction'] as num? ?? 0).toDouble();
        index = (message['index'] as num? ?? 0).toInt();
        count = (message['count'] as num? ?? 0).toInt();
        title = message['title'] as String? ?? '';
        notifyListeners();
      default:
        if (!(_answer?.isCompleted ?? true)) _answer!.complete(message);
    }
  }

  Future<Map<String, Object?>> _ask(String command) async {
    Native.instance.onMigration = _onMessage;
    if (_ready == null) {
      _ready = Completer<void>();
      await Native.instance.engineLoad('migrate.html');
    }
    await _ready!.future.timeout(const Duration(seconds: 30));
    final answer = _answer = Completer<Map<String, Object?>>();
    Native.instance.engineSend(jsonEncode({'command': command}));
    return answer.future;
  }

  /// Moves everything, and returns whether it arrived.
  Future<bool> run() async {
    state = MoveState.moving;
    fraction = 0;
    notifyListeners();
    try {
      final result = await _ask('move');
      if (result['event'] != 'done') {
        needed = (result['needed'] as num? ?? 0).toInt();
        state = result['reason'] == 'space' ? MoveState.needsSpace : MoveState.failed;
        notifyListeners();
        return false;
      }
      await _adopt(result);
      state = MoveState.done;
      notifyListeners();
      return true;
    } on Object catch (error) {
      debugPrint('Moving the library: $error');
      _ready = null;
      state = MoveState.failed;
      notifyListeners();
      return false;
    }
  }

  Future<void> _adopt(Map<String, Object?> result) async {
    List<Map<String, Object?>> list(String key) => [
      for (final item in (result[key] as List? ?? const [])) (item as Map).cast<String, Object?>(),
    ];
    if (result['settings'] case final Map<Object?, Object?> old) {
      settings.replace(convertSettings(old.cast<String, Object?>()));
      await settings.flush();
    }
    await library.adopt(
      [for (final record in list('books')) Book(record)],
      [for (final font in list('fonts')) CustomFont.fromJson(font)],
    );
  }

  /// Erases the old library if everything in the new one is sound. Called on
  /// launches after the one that moved it.
  Future<void> cleanUp() async {
    final moved = library.moved;
    if (moved == null || moved['cleaned'] == true) return;
    final ids = [
      for (final book in library.books)
        if (book.added <= (moved['at'] as num? ?? 0)) book.id,
    ];
    final damaged = await Native.instance.damagedBooks(ids);
    if (damaged.isNotEmpty) {
      debugPrint('Keeping the old library: ${damaged.length} books differ');
      return;
    }
    final result = await _ask('erase');
    if (result['event'] != 'erased') return;
    library.moved = {...moved, 'cleaned': true};
    await library.flush();
  }

  @override
  void dispose() {
    if (Native.instance.onMigration == _onMessage) Native.instance.onMigration = null;
    super.dispose();
  }
}

/// Version 2 settings in the form of this version. Most carry over as they
/// are; a dark or light appearance picks among the new themes.
Map<String, Object?> convertSettings(Map<String, Object?> old) => {
  for (final MapEntry(:key, :value) in old.entries)
    if (key != 'brightness' && key != 'brightnessLevel') key: ?value,
};
