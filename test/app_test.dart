import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unfurl/app.dart';
import 'package:unfurl/data/importer.dart';
import 'package:unfurl/data/library.dart';
import 'package:unfurl/data/migration.dart';
import 'package:unfurl/data/settings.dart';
import 'package:unfurl/data/store.dart';
import 'package:unfurl/engine.dart';
import 'package:unfurl/look/backdrop.dart';
import 'package:unfurl/look/strings.dart';
import 'package:unfurl/native.dart';
import 'package:unfurl/reader/contents.dart';
import 'package:unfurl/reader/selection_bar.dart';
import 'package:unfurl/shelf/grid.dart';
import 'package:unfurl/shelf/stage.dart';
import 'package:unfurl/ui/toast.dart';

const _channel = MethodChannel('unfurl');

/// Stands in for Android and for the reading page: it records what the app
/// asks for and answers like they would.
class FakeDevice {
  FakeDevice(this.tester);

  final WidgetTester tester;
  final calls = <MethodCall>[];
  final commands = <Map<String, Object?>>[];
  Map<String, Object?> contents = {
    'chapters': [
      for (var i = 0; i < 40; i++) {'label': '第${i + 1}章 晨雾', 'level': 0, 'start': 100 * i},
    ],
    'cancelled': <Object?>[],
    'marks': {'charset': 'UTF-8', 'add': <Object?>[], 'cut': <Object?>[]},
  };

  void install() =>
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'engineLoad':
            send({'event': 'ready'});
          case 'engineSend':
            final message = jsonDecode(call.arguments as String) as Map<String, Object?>;
            commands.add(message);
            _answer(message);
          case 'systemBrightness':
            return 0.2;
          case 'pickFolder':
            return {'uri': 'content://files/tree/primary%3ABooks', 'name': 'Books'};
          case 'scanFolder':
            return folder;
          case 'hashDocument':
            return _content(call);
          case 'importBook':
            return {'id': _content(call), 'size': 1};
          case 'damagedBooks':
            return <String>[];
        }
        return null;
      });

  /// The files in the shared folder, and which book each one holds.
  List<Map<String, Object?>> folder = [];
  Map<String, String> contentsOf = {};

  String _content(MethodCall call) =>
      contentsOf[((call.arguments as Map)['uri'] as String).split('%2F').last]!;

  void _answer(Map<String, Object?> message) {
    final id = (message['book'] as Map?)?['id'];
    void reply(Object? value) =>
        send({'event': 'reply', 'request': message['request'], 'value': value});
    switch (message['command']) {
      case 'open':
        send({
          'event': 'location', 'id': id, 'chapterIndex': 3, 'chapter': '第4章 晨雾', 'page': 2, //
          'total': 9, 'percentage': 0.25, 'position': {'offset': 320},
        });
        send({'event': 'opened', 'id': id, ...contents});
      case 'setHeadings':
        contents = {
          ...contents,
          'chapters': [
            {'label': '167、重逢', 'level': 0, 'manual': true, 'start': 330},
            ...contents['chapters']! as List,
          ],
          'marks': {
            'charset': 'UTF-8',
            'add': [
              [330, 336],
            ],
            'cut': <Object?>[],
          },
        };
        reply(contents);
      case 'dropHeadings':
        final starts = message['starts']! as List;
        contents = {
          ...contents,
          'chapters': [
            for (final chapter in contents['chapters']! as List)
              if (!starts.contains((chapter as Map)['start'])) chapter,
          ],
          'cancelled': [
            for (final start in starts) {'start': start, 'title': '第一天他回到家'},
          ],
          'marks': {'charset': 'UTF-8', 'add': <Object?>[], 'cut': starts},
        };
        reply(contents);
      case 'setMarks':
        reply(contents);
      case 'similar':
        reply({
          'pattern': '…、',
          'items': [
            for (var i = 0; i < 12; i++)
              {
                'start': 1000 + i * 50,
                'end': 1006 + i * 50,
                'title': '${168 + i}、标题',
                'on': i < 10,
              },
          ],
        });
      case 'inspect':
        reply(<String, Object?>{});
    }
  }

  void send(Map<String, Object?> message) => tellApp('engineMessage', jsonEncode(message));

  void tellApp(String method, Object? arguments) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'unfurl',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, arguments)),
        (_) {},
      );
}

void main() {
  late Directory files;
  late FakeDevice device;
  late Library library;
  late Settings settings;
  late Engine engine;
  late Importer importer;

  Future<void> start(WidgetTester tester, {int books = 12}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    language = Language.zhHans;
    Shaders.enabled = false;
    addTearDown(() => Shaders.enabled = true);
    device = FakeDevice(tester)..install();
    files = Directory.systemTemp.createTempSync('unfurl');
    addTearDown(() {
      try {
        files.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows keeps a file that is still being written.
      }
    });
    library = Library(files.path);
    settings = Settings(JsonFile('${files.path}/settings.json'));
    if (books > 0) {
      File('${files.path}/library.json').writeAsStringSync(
        jsonEncode({
          'version': 3,
          'books': [
            for (var i = 0; i < books; i++)
              {
                'id': 'book$i', 'name': '书$i.txt', 'format': 'TXT', 'size': 300000 + i * 90000, //
                'added': 1000 + i,
                'metaVersion': 1,
                'title': '第$i本书',
                'author': i.isEven ? '沈青禾' : '',
                'progress': i / 12, 'lastRead': 1000 + i,
              },
          ],
        }),
      );
    }
    await tester.runAsync(library.load);
    engine = Engine(library, settings);
    Native.instance.insets.value = const EdgeInsets.only(top: 52, bottom: 48);
    await tester.pumpWidget(
      UnfurlApp(
        services: Services(
          library: library,
          settings: settings,
          engine: engine,
          migration: Migration(library, settings),
          importer: importer = Importer(library, JsonFile('${files.path}/imports.json')),
          version: '3.0.0',
          cache: files.path,
          move: false,
        ),
      ),
    );
    await settle(tester);
  }

  Finder button(Term term) => find.bySemanticsLabel(term.text).hitTestable();

  testWidgets('an empty shelf invites importing', (tester) async {
    await start(tester, books: 0);
    expect(find.text(Term.emptyTitle.text), findsOneWidget);
    await tester.tap(find.text(Term.importBooks.text));
    await settle(tester);
    expect(find.text(Term.folderHint.text), findsOneWidget);
    await tester.tap(find.text(Term.chooseFiles.text));
    await settle(tester);
    expect(device.calls.map((call) => call.method), contains('pick'));
  });

  testWidgets('importing a folder skips what is on the shelf', (tester) async {
    await start(tester, books: 3);
    Map<String, Object?> file(String name, int size, {int modified = 1}) => {
      'uri': 'content://files/tree/primary%3ABooks/document/primary%3ABooks%2F$name',
      'name': name,
      'size': size,
      'modified': modified,
    };
    device.folder = [
      file('书0.txt', 300000), // On the shelf, with the same contents.
      file('书1.txt', 390000), // Same name and size, but another book.
      file('新书.epub', 5000, modified: 9),
      file('重复.txt', 7000), // A copy of a book on the shelf by another name.
    ];
    device.contentsOf = {
      '书0.txt': 'book0',
      '书1.txt': 'other',
      '新书.epub': 'new',
      '重复.txt': 'book2',
    };

    await tester.tap(button(Term.importBooks));
    await settle(tester);
    await tester.tap(find.text(Term.chooseFolder.text));
    await settle(tester);
    expect(find.text('Books'), findsOneWidget);
    expect(find.text(Term.foundNew({'n': 3})), findsOneWidget);
    expect(find.text(Term.skippedKnown({'n': 1})), findsOneWidget);
    await tester.tap(find.text(Term.importCount({'n': 3})));
    await settle(tester);
    expect(library.length, 5);
    expect(library['new']!.name, '新书.epub');
    expect(find.text(Term.imported({'n': 2})), findsOneWidget);
    expect(find.text(Term.importedSkipped({'n': 1})), findsOneWidget);

    // Everything is known now, and a removed book is not brought back unasked.
    unawaited(library.remove('new'));
    await settle(tester, 4000);
    await tester.tap(button(Term.importBooks));
    await settle(tester);
    expect(find.text(Term.foundNone.text), findsOneWidget);
    expect(find.text(Term.removedBefore.text), findsOneWidget);
    expect(importer.found.single.chosen, false);
    expect(device.calls.where((call) => call.method == 'hashDocument'), hasLength(2));
  });

  testWidgets('browsing, themes and the details of a book', (tester) async {
    await start(tester);
    expect(find.byType(ShelfStage), findsOneWidget);
    final before = tester.widget<ShelfStage>(find.byType(ShelfStage)).focusId;
    await tester.drag(find.byType(ShelfStage), const Offset(-300, 0));
    await settle(tester);
    expect(tester.widget<ShelfStage>(find.byType(ShelfStage)).focusId, isNot(before));

    await tester.tap(button(Term.settings));
    await settle(tester);
    expect(find.text(Term.ambient.text), findsOneWidget);
    await tester.tap(find.text(Term.sceneStars.text));
    await settle(tester);
    expect(settings.darkScene, 'stars');
    expect(settings.appearance, 'dark');
    await tester.dragUntilVisible(
      find.text(Term.grid.text),
      find.text(Term.ambient.text),
      const Offset(0, -120),
    );
    await settle(tester);
    await tester.tap(find.text(Term.grid.text));
    await settle(tester);
    expect(find.byType(ShelfGrid), findsOneWidget);
    await tester.tapAt(const Offset(200, 100));
    await settle(tester);
    expect(find.text(Term.ambient.text), findsNothing);

    await tester.longPress(find.text('第11本书'));
    await settle(tester);
    expect(find.text(Term.addedOn.text), findsOneWidget);
    await tester.tap(button(Term.editTitle));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), '新名字');
    await tester.tap(find.text(Term.save.text));
    await settle(tester);
    expect(library['book11']!.title, '新名字');
    await tester.tap(find.text(Term.delete.text));
    await settle(tester);
    expect(find.text(Term.deleteAsk.text), findsOneWidget);
    await tester.tap(find.text(Term.delete.text));
    await settle(tester);
    expect(library['book11'], isNull);
  });

  testWidgets('searching', (tester) async {
    await start(tester);
    await tester.tap(button(Term.search));
    await settle(tester);
    await tester.enterText(find.byType(EditableText), '没有这本');
    await settle(tester);
    expect(find.text(Term.noMatch.text), findsOneWidget);
    await tester.tap(button(Term.close));
    await settle(tester);
    expect(find.byType(ShelfStage), findsOneWidget);
  });

  Future<void> openBook(WidgetTester tester) async {
    await tester.tap(find.text(Term.continueReading.text));
    await settle(tester);
    expect(engine.state, EngineState.ready);
  }

  MethodCall lastView() => device.calls.lastWhere(
    (call) => call.method == 'engineView' && (call.arguments as Map).containsKey('touch'),
  );

  testWidgets('reading: bars, contents, settings and closing', (tester) async {
    await start(tester);
    await openBook(tester);
    expect((lastView().arguments as Map)['touch'], true);

    device.send({'event': 'tap', 'x': 0.5, 'y': 0.5});
    await settle(tester);
    expect((lastView().arguments as Map)['touch'], false);
    expect(find.text('第4章 晨雾'), findsOneWidget);

    await tester.tap(find.text(Term.settings.text).hitTestable());
    await settle(tester);
    await tester.tap(find.text(Term.dusk.text));
    await settle(tester);
    expect(settings.pageTheme.id, 'dusk');
    await tester.tapAt(const Offset(200, 120));
    await settle(tester);

    await tester.tap(find.text(Term.contents.text).hitTestable());
    await settle(tester);
    expect(find.text('第5章 晨雾'), findsOneWidget);
    await tester.tap(find.text('第5章 晨雾'));
    await settle(tester);
    expect(device.commands.last, containsPair('command', 'jump'));
    expect((lastView().arguments as Map)['touch'], true);

    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(ShelfStage), findsOneWidget);
    expect(engine.state, EngineState.idle);
    expect(library.books.where((book) => book.position != null), isNotEmpty);
  });

  testWidgets('setting a chapter, and the lines like it', (tester) async {
    await start(tester);
    await openBook(tester);
    device.send({
      'event': 'selection',
      'text': '重逢',
      'box': {'left': 60, 'top': 400, 'right': 110, 'bottom': 424},
      'passage': {'start': 330, 'end': 336, 'title': '167、重逢', 'check': 'ok'},
    });
    await settle(tester);
    expect(find.byType(SelectionBar), findsOneWidget);
    expect(find.text('167、重逢'), findsOneWidget);
    await tester.tap(find.text(Term.setHeading.text));
    await settle(tester);
    expect(engine.chapters.first.manual, true);
    expect(find.text(Term.similarToSet({'n': 10, 'p': '…、'})), findsOneWidget);

    await tester.tap(find.text(Term.review.text));
    await settle(tester);
    expect(find.byType(SimilarSheet), findsOneWidget);
    await tester.tap(find.text('169、标题'));
    await settle(tester);
    await tester.tap(find.text(Term.setCount({'n': 9})));
    await settle(tester);
    final command = device.commands.lastWhere((c) => c['command'] == 'setHeadings');
    expect(command['ranges'], hasLength(9));
    Toasts.instance.dismiss('heading');
    await settle(tester);
  });

  testWidgets('taking a wrong chapter out of the contents', (tester) async {
    await start(tester);
    await openBook(tester);
    device.send({'event': 'tap', 'x': 0.5, 'y': 0.5});
    await settle(tester);
    await tester.tap(find.text(Term.contents.text).hitTestable());
    await settle(tester);
    await tester.tap(find.text(Term.tidy.text));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('${Term.dropHeading.text} 第4章 晨雾'));
    await settle(tester);
    expect(engine.chapters.any((chapter) => chapter.start == 300), false);
    expect(engine.marks!['cut'], [300]);
    Toasts.instance.dismiss('heading');
    await settle(tester);
  });

  testWidgets('every theme paints', (tester) async {
    await start(tester);
    Shaders.enabled = true;
    for (final id in ['paper', 'clouds', 'petals', 'hills']) {
      settings.set({'appearance': 'light', 'lightScene': id});
      await settle(tester, 120);
    }
    for (final id in ['stars', 'rain', 'fireflies', 'aurora']) {
      settings.set({'appearance': 'dark', 'darkScene': id});
      await settle(tester, 120);
    }
    Shaders.enabled = false;
    await settle(tester, 480);
  });
}

/// The backdrop never stops moving, so wait for a time instead of for rest.
Future<void> settle(WidgetTester tester, [int milliseconds = 1600]) async {
  for (var i = 0; i < milliseconds / 120; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
    await tester.pump(const Duration(milliseconds: 120));
  }
}
