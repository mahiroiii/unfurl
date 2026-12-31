import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// A document the reader picked; its bytes stay with Android until imported.
class PickedFile {
  PickedFile(Map<Object?, Object?> info)
    : uri = info['uri']! as String,
      name = info['name']! as String,
      size = (info['size'] as num? ?? 0).toInt(),
      modified = (info['modified'] as num? ?? 0).toInt();

  final String uri;
  final String name;

  /// In bytes, or 0 if the provider does not say.
  final int size;

  /// When it last changed, in milliseconds, or 0.
  final int modified;
}

/// The page as it was on screen.
class PagePicture {
  PagePicture(Map<Object?, Object?> info)
    : width = info['width']! as int,
      height = info['height']! as int,
      pixels = info['pixels']! as Uint8List;

  final int width;
  final int height;
  final Uint8List pixels;
}

/// The Android side of the app: the window, the file picker and the view the
/// reading page lives in. See ReaderActivity.java.
class Native {
  Native._() {
    _channel.setMethodCallHandler(_onCall);
  }

  static final Native instance = Native._();
  static const _channel = MethodChannel('unfurl');

  /// Room for the system bars and cutouts, the same whether bars are shown.
  final ValueNotifier<EdgeInsets> insets = ValueNotifier(EdgeInsets.zero);

  void Function(int direction)? onVolumeKey;
  void Function(String message)? onEngineMessage;
  void Function()? onEngineLost;
  void Function(String message)? onMigration;

  Future<void> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'insets':
        _setInsets(call.arguments as Map<Object?, Object?>);
      case 'volumeKey':
        onVolumeKey?.call(call.arguments as int);
      case 'engineMessage':
        onEngineMessage?.call(call.arguments as String);
      case 'engineLost':
        onEngineLost?.call();
      case 'migration':
        onMigration?.call(call.arguments as String);
    }
  }

  void _setInsets(Map<Object?, Object?> value) {
    double side(String name) => (value[name] as num? ?? 0).toDouble();
    insets.value = EdgeInsets.fromLTRB(side('left'), side('top'), side('right'), side('bottom'));
  }

  Future<Map<Object?, Object?>> start() async {
    final info = await _channel.invokeMapMethod<Object?, Object?>('start');
    _setInsets(info!['insets']! as Map<Object?, Object?>);
    return info;
  }

  /// Changes the parts of the window that are given. With [launch], the
  /// colours are also what the window opens with next time.
  Future<void> window({
    Color? color,
    bool? dark,
    bool launch = false,
    bool? immersive,
    bool? keepAwake,
    bool? volumeKeys,
    double? brightness,
  }) => _channel.invokeMethod('window', {
    'color': ?color?.toARGB32(),
    'dark': ?dark,
    if (launch) 'launch': true,
    'immersive': ?immersive,
    'keepAwake': ?keepAwake,
    'volumeKeys': ?volumeKeys,
    'brightness': ?brightness,
  });

  /// The system brightness as linear light from 0 to 1, or -1 if unknown.
  Future<double> systemBrightness() async =>
      await _channel.invokeMethod<double>('systemBrightness') ?? -1;

  /// `tick` as things snap into place, `press`, `long` and `stamp`.
  void haptic([String kind = 'tick']) => unawaited(_channel.invokeMethod('haptic', kind));

  Future<List<PickedFile>> pick({bool multiple = false}) async {
    final files = await _channel.invokeListMethod<Map<Object?, Object?>>('pick', {
      'multiple': multiple,
    });
    return [for (final file in files ?? const []) PickedFile(file)];
  }

  /// Lets the reader share a folder, which stays readable from then on.
  Future<({String uri, String name})?> pickFolder() async {
    final folder = await _channel.invokeMapMethod<Object?, Object?>('pickFolder');
    return folder == null ? null : (uri: folder['uri']! as String, name: folder['name']! as String);
  }

  Future<void> forgetFolder(String uri) => _channel.invokeMethod('forgetFolder', {'uri': uri});

  /// The files below a shared folder with one of [extensions].
  Future<List<PickedFile>> scanFolder(String uri, List<String> extensions) async {
    final files = await _channel.invokeListMethod<Map<Object?, Object?>>('scanFolder', {
      'uri': uri,
      'extensions': extensions,
    });
    return [for (final file in files ?? const []) PickedFile(file)];
  }

  /// The id a document would have as a book.
  Future<String> hashDocument(String uri) async =>
      (await _channel.invokeMethod<String>('hashDocument', {'uri': uri}))!;

  /// Stores a document as a book and returns its id and size.
  Future<({String id, int size})> importBook(String uri) async {
    final info = await _channel.invokeMapMethod<Object?, Object?>('importBook', {'uri': uri});
    return (id: info!['id']! as String, size: info['size']! as int);
  }

  Future<void> importFont(String uri, String name) =>
      _channel.invokeMethod('importFont', {'uri': uri, 'name': name});

  /// Books whose stored bytes are missing or not what their id says.
  Future<List<String>> damagedBooks(List<String> ids) async =>
      await _channel.invokeListMethod<String>('damagedBooks', {'ids': ids}) ?? const [];

  // ----------------------------------------------------------- reading page

  Future<void> engineLoad(String page) => _channel.invokeMethod('engineLoad', {'page': page});

  void engineSend(String message) => unawaited(_channel.invokeMethod('engineSend', message));

  /// Shows the page under the interface. With [touch] it takes the touches
  /// that land outside of [covered], given in physical pixels.
  Future<void> engineView({bool? visible, bool? touch, List<Rect>? covered, Color? paper}) =>
      _channel.invokeMethod('engineView', {
        'visible': ?visible,
        'touch': ?touch,
        if (covered != null)
          'covered': [
            for (final rect in covered) ...[rect.left, rect.top, rect.right, rect.bottom],
          ],
        'paper': ?paper?.toARGB32(),
      });

  /// The page on screen, also saved as a JPEG if a [path] is given.
  Future<PagePicture?> engineSnapshot({String? path}) async {
    final info = await _channel.invokeMapMethod<Object?, Object?>('engineSnapshot', {'path': path});
    return info == null ? null : PagePicture(info);
  }
}
