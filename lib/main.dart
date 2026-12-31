import 'package:flutter/widgets.dart';

import 'app.dart';
import 'data/importer.dart';
import 'data/library.dart';
import 'data/migration.dart';
import 'data/settings.dart';
import 'data/store.dart';
import 'engine.dart';
import 'look/backdrop.dart';
import 'look/scene.dart';
import 'native.dart';
import 'shelf/cover_images.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final info = await Native.instance.start();
  final files = info['files']! as String;
  final settings = Settings(JsonFile('$files/settings.json'));
  final library = Library(files);
  final importer = Importer(library, JsonFile('$files/imports.json'));
  await Future.wait([settings.load(), library.load(), importer.load()]);
  CoverImages.instance.locate = library.coverFile;

  // The first frame already shows the theme's own backdrop.
  final dark = settings.resolve(binding.platformDispatcher.platformBrightness) == Brightness.dark;
  await Shaders.load(sceneById(dark ? settings.darkScene : settings.lightScene, dark: dark).shader);

  final engine = Engine(library, settings)..curlSupported = info['curl'] == true;
  runApp(
    UnfurlApp(
      services: Services(
        library: library,
        settings: settings,
        engine: engine,
        migration: Migration(library, settings),
        importer: importer,
        version: info['version'] as String? ?? '',
        cache: info['cache']! as String,
        move: library.fresh && info['oldLibrary'] == true,
      ),
    ),
  );
}
