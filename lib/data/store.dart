import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A JSON file that is whole at any moment: a new version is written beside
/// it, flushed to disk and then renamed over it, keeping the last one as a
/// backup.
class JsonFile {
  JsonFile(String path) : _file = File(path);

  final File _file;
  Future<void> _writing = Future.value();
  Object? _next;
  bool _queued = false;

  File get _backup => File('${_file.path}.bak');

  Future<Object?> read() async {
    for (final file in [_file, _backup]) {
      try {
        if (await file.exists()) return jsonDecode(await file.readAsString());
      } on FormatException {
        continue;
      } on FileSystemException {
        continue;
      }
    }
    return null;
  }

  /// Writes [value], or whatever newer value arrives before its turn comes.
  Future<void> write(Object? value) {
    _next = value;
    if (_queued) return _writing;
    _queued = true;
    return _writing = _writing.catchError((_) {}).then((_) async {
      _queued = false;
      final text = jsonEncode(_next);
      await _file.parent.create(recursive: true);
      final part = File('${_file.path}.part');
      await part.writeAsString(text, flush: true);
      if (await _file.exists()) await _file.rename(_backup.path);
      await part.rename(_file.path);
    });
  }

  Future<void> delete() => _writing = _writing.catchError((_) {}).then((_) async {
    for (final file in [_file, _backup]) {
      if (await file.exists()) await file.delete();
    }
  });
}
