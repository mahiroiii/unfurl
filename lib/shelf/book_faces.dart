import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../look/type.dart';
import 'cover.dart';
import 'cover_images.dart';
import 'geometry.dart';
import 'vertical_text.dart';

double _luminance(Color color) => 0.299 * color.r + 0.587 * color.g + 0.114 * color.b;

/// Pictures of the faces of books, drawn once and then put in place by the
/// painter on every frame.
class BookFaces {
  final _pictures = <String, ui.Image>{};

  ui.Image _picture(String key, Size size, double scale, void Function(Canvas, Size) paint) {
    if (_pictures.remove(key) case final kept?) {
      _pictures[key] = kept;
      return kept;
    }
    final width = max(1, (size.width * scale).round());
    final height = max(1, (size.height * scale).round());
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(width / size.width, height / size.height);
    paint(canvas, size);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    _pictures[key] = image;
    while (_pictures.length > 64) {
      _pictures.remove(_pictures.keys.first)!.dispose();
    }
    return image;
  }

  void dispose() {
    for (final image in _pictures.values) {
      image.dispose();
    }
    _pictures.clear();
  }

  /// The front: the book's own picture, or the design drawn for it. [near]
  /// ones are drawn at full sharpness.
  ui.Image front(Book book, int number, BookSize size, double scale, {required bool near}) {
    final own = CoverImages.instance.of(book);
    if (own != null) return own;
    final key = 'f|${book.id}|${book.title}|${book.author}|$number|${size.width.round()}|$near';
    return _picture(
      key,
      Size(size.width, size.height),
      scale * (near ? 1.24 : 0.55),
      CoverDesign(book, number).paint,
    );
  }

  ui.Image spine(Book book, int number, BookSize size, double scale, {required bool tinted}) {
    final ring = (book.progress * 40).round();
    final key =
        's|${book.id}|${book.title}|${book.author}|$number|${size.thickness.toStringAsFixed(1)}'
        '|${size.height.round()}|$tinted|${book.coverVersion}|$ring';
    return _picture(
      key,
      Size(size.thickness, size.height),
      scale * 1.15,
      (canvas, face) => _paintSpine(canvas, face, book, number, tinted: tinted),
    );
  }

  /// The back, which carries on from the spine as a jacket does.
  ui.Image back(Book book, int number, BookSize size, double scale, {required bool tinted}) {
    final key = 'b|${book.id}|$number|${size.width.round()}|$tinted|${book.coverVersion}';
    return _picture(
      key,
      Size(size.width, size.height),
      scale * 0.6,
      (canvas, face) => _paintBack(canvas, face, _Jacket(book, number, tinted: tinted)),
    );
  }

  /// The edges of the leaves, seen from above and from the side.
  ui.Image get leaves => _picture('leaves', const Size(48, 64), 2, (canvas, size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFF4EFE4));
    final random = Random(4);
    for (var x = 0.0; x < size.width; x += 1.1) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..strokeWidth = 0.5
          ..color = const Color(0xFF8E7F63).withValues(alpha: 0.10 + 0.30 * random.nextDouble()),
      );
    }
  });
}

/// The colours of a spine and the back it runs on to.
class _Jacket {
  _Jacket(Book book, int number, {required bool tinted}) {
    final tint = book.hasCover && book.tint != null
        ? Color.fromARGB(255, book.tint![0], book.tint![1], book.tint![2])
        : CoverDesign(book, number).cloth;
    const ivory = Color(0xFFF7F4EC);
    ground = tinted ? tint : ivory;
    ink = _on(ground);
    band = tinted ? ink.withValues(alpha: 0.13) : tint;
    bandInk = tinted ? ink : _on(tint);
    rule = (tinted ? ink : tint).withValues(alpha: 0.55);
  }

  static Color _on(Color ground) =>
      _luminance(ground) > 0.58 ? const Color(0xFF1F1E1C) : const Color(0xFFF7F2E8);

  late final Color ground;
  late final Color ink;
  late final Color band;
  late final Color bandInk;
  late final Color rule;

  static Rect bandOn(Size size) =>
      Rect.fromLTWH(0, size.height * 0.045, size.width, size.height * 0.085);

  /// The ground, the band that holds the number, and the rules around it.
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final area = bandOn(size);
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    canvas.drawRect(area, Paint()..color = band);
    final line = Paint()
      ..color = rule
      ..strokeWidth = max(0.7, h * 0.0022);
    for (final y in [area.top - h * 0.010, area.bottom + h * 0.010, h * 0.915]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }
}

void _paintBack(Canvas canvas, Size size, _Jacket jacket) {
  jacket.paint(canvas, size);
  // The joint beside the spine, which is on the right seen from behind.
  final area = Offset.zero & size;
  canvas.drawRect(
    area,
    Paint()
      ..shader = ui.Gradient.linear(
        area.centerLeft,
        area.centerRight,
        const [
          Color(0x1F000000),
          Color(0x00000000),
          Color(0x00000000),
          Color(0x26000000),
          Color(0x1AFFFFFF),
          Color(0x33000000),
        ],
        const [0, 0.05, 0.90, 0.955, 0.98, 1],
      ),
  );
}

void _paintSpine(Canvas canvas, Size size, Book book, int number, {required bool tinted}) {
  final t = size.width;
  final h = size.height;
  final area = Offset.zero & size;
  final jacket = _Jacket(book, number, tinted: tinted)..paint(canvas, size);
  final ink = jacket.ink;
  final band = _Jacket.bandOn(size);
  final label = TextPainter(
    text: TextSpan(
      text: '$number'.padLeft(2, '0'),
      style: Type.title.copyWith(
        color: jacket.bandInk,
        fontSize: min(t * 0.36, h * 0.040),
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  label.paint(canvas, band.center - Offset(label.width / 2, label.height / 2));

  final top = band.bottom + h * 0.040;
  final bottom = h * 0.885;
  final hasAuthor = book.author.isNotEmpty;
  final split = hasAuthor ? top + (bottom - top) * 0.70 : bottom;
  paintVertical(
    canvas,
    Rect.fromLTRB(0, top, t, split),
    book.title,
    Type.title.copyWith(color: ink),
    maxSize: min(t * 0.50, h * 0.054),
    minSize: min(t * 0.34, h * 0.036),
    spacing: 0.10,
  );
  if (hasAuthor) {
    paintVertical(
      canvas,
      Rect.fromLTRB(0, split + h * 0.018, t, bottom),
      book.author,
      Type.base.copyWith(color: ink.withValues(alpha: 0.60), fontWeight: FontWeight.w500),
      maxSize: min(t * 0.29, h * 0.030),
      minSize: min(t * 0.22, h * 0.022),
      spacing: 0.10,
    );
  }

  // How far it has been read, as a ring at the foot.
  final centre = Offset(t / 2, h * 0.952);
  final radius = min(t * 0.13, h * 0.0145);
  final ring = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = max(0.9, radius * 0.27)
    ..color = ink.withValues(alpha: 0.28);
  canvas.drawCircle(centre, radius, ring);
  if (book.finished) {
    canvas.drawCircle(centre, radius * 0.55, Paint()..color = ink.withValues(alpha: 0.9));
  } else if (book.progress > 0.002) {
    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      -pi / 2,
      2 * pi * book.progress,
      false,
      ring
        ..color = tinted ? ink : const Color(0xFFD15B40)
        ..strokeCap = StrokeCap.round,
    );
  }

  // Rounded by the light: bright along the middle, dark at the joints.
  canvas.drawRect(
    area,
    Paint()
      ..shader = ui.Gradient.linear(
        area.centerLeft,
        area.centerRight,
        const [
          Color(0x3D000000),
          Color(0x0A000000),
          Color(0x3DFFFFFF),
          Color(0x05FFFFFF),
          Color(0x40000000),
        ],
        const [0, 0.20, 0.44, 0.72, 1],
      ),
  );
}
