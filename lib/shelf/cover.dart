import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../look/type.dart';
import 'cover_images.dart';
import 'vertical_text.dart';

int _hash(String text) {
  var value = 2166136261;
  for (final unit in text.codeUnits) {
    value = ((value ^ unit) * 16777619) & 0xffffffff;
  }
  return value;
}

/// Colours of a drawn cover: paper around it, cloth or ink on it, and a
/// contrasting accent.
class _Dye {
  const _Dye(this.cloth, this.print, this.accent, this.paper);

  final Color cloth;

  /// Text and line work on the cloth.
  final Color print;
  final Color accent;
  final Color paper;
}

const _dyes = [
  _Dye(Color(0xFF1C1E24), Color(0xFFEDE8DC), Color(0xFFD2694C), Color(0xFFF1EEE6)), // 墨
  _Dye(Color(0xFF1F3552), Color(0xFFEAE7DC), Color(0xFFDDAE62), Color(0xFFF1EFE7)), // 靛
  _Dye(Color(0xFF23402F), Color(0xFFEAEBDD), Color(0xFFD9B86C), Color(0xFFF1F1E6)), // 松
  _Dye(Color(0xFF6A262B), Color(0xFFF4E9DC), Color(0xFFE8BC7E), Color(0xFFF5EEE4)), // 绛
  _Dye(Color(0xFF3A2D52), Color(0xFFEFE8EC), Color(0xFFE0A2B6), Color(0xFFF2EEEB)), // 黛
  _Dye(Color(0xFFCFDEE1), Color(0xFF1F353E), Color(0xFFBC4A31), Color(0xFFF7F8F4)), // 月白
  _Dye(Color(0xFFE6CFCB), Color(0xFF4A2B2D), Color(0xFFA83F4C), Color(0xFFFBF5F2)), // 藕荷
  _Dye(Color(0xFF94502F), Color(0xFFF8ECDD), Color(0xFFF1CB85), Color(0xFFF7EFE5)), // 赭
  _Dye(Color(0xFF4F7F79), Color(0xFFF0F2E8), Color(0xFFF0C987), Color(0xFFF1F3EC)), // 青瓷
  _Dye(Color(0xFFDFC98F), Color(0xFF3C301A), Color(0xFFA8432C), Color(0xFFFAF5E8)), // 秋香
];

/// The design a book without a picture gets, always the same for that book:
/// one of two layouts, a pair of colours and a motif.
class CoverDesign {
  CoverDesign._(this.book, this.number) : _seed = _hash(book.id);

  factory CoverDesign(Book book, int number) => CoverDesign._(book, number);

  final Book book;

  /// Its place in the order books were added, from 1.
  final int number;
  final int _seed;

  _Dye get _dye => _dyes[_seed % _dyes.length];
  bool get _slip => (_seed >> 7) % 5 < 3;
  int get _motif => (_seed >> 11) % 8;

  Color get cloth => _dye.cloth;
  Color get print => _dye.print;
  Color get accent => _dye.accent;

  String get code => 'NO.${'$number'.padLeft(3, '0')}';
  String get serial {
    final format = book.format.length > 4 ? book.format.substring(0, 4) : book.format;
    return '$format-${'${_seed % 100000}'.padLeft(5, '0')}';
  }

  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _slip ? _paintBound(canvas, size) : _paintCatalogue(canvas, size);
    canvas.restore();
  }

  /// A thread-bound book: cloth, a printed motif, and the title on a slip.
  void _paintBound(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final area = Offset.zero & size;
    canvas.drawRect(area, Paint()..color = _dye.cloth);
    _paintMotif(canvas, area, 0.30);
    // The weave of the cloth.
    final weave = Paint()
      ..color = _dye.print.withValues(alpha: 0.045)
      ..strokeWidth = max(0.5, w * 0.0028);
    for (var x = 0.0; x < w; x += w * 0.014) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), weave);
    }
    for (var y = 0.0; y < h; y += w * 0.014) {
      canvas.drawLine(Offset(0, y), Offset(w, y), weave);
    }
    // Stitches along the spine.
    final thread = Paint()
      ..color = _dye.print.withValues(alpha: 0.62)
      ..strokeWidth = max(0.8, w * 0.007);
    final edge = w * 0.085;
    canvas.drawLine(Offset(edge, 0), Offset(edge, h), thread);
    for (final y in [0.07, 0.30, 0.70, 0.93]) {
      canvas.drawLine(Offset(0, h * y), Offset(edge, h * y), thread);
    }

    final title = book.title.characters;
    final columns = title.length > 11 ? 2 : 1;
    final slip = Rect.fromLTWH(
      w * (columns == 2 ? 0.635 : 0.70),
      h * 0.075,
      w * (columns == 2 ? 0.275 : 0.205),
      h * min(0.74, 0.30 + title.length * 0.050),
    );
    canvas.drawRect(
      slip.shift(Offset(w * 0.006, w * 0.010)),
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.012),
    );
    canvas.drawRect(slip, Paint()..color = const Color(0xFFF8F4E9));
    canvas.drawRect(
      slip.deflate(w * 0.014),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = max(0.6, w * 0.0045)
        ..color = const Color(0xB32A2620),
    );
    paintVertical(
      canvas,
      slip.deflate(w * 0.014).deflateBy(EdgeInsets.symmetric(vertical: w * 0.045)),
      book.title,
      Type.title.copyWith(color: const Color(0xFF26221C)),
      maxSize: w * 0.105,
      minSize: w * 0.05,
      columns: columns,
      center: true,
    );

    // A seal with the author's name, or the number of the book.
    final name = book.author.characters.take(4).toList();
    final stamp = w * 0.125;
    final seal = Rect.fromLTWH(slip.right - stamp, slip.bottom + h * 0.030, stamp, stamp);
    canvas.drawRRect(
      RRect.fromRectAndRadius(seal, Radius.circular(stamp * 0.12)),
      Paint()..color = const Color(0xFFC23B2A),
    );
    final cjk = name.isNotEmpty && name.every((c) => c.runes.first >= 0x2E80);
    if (cjk) {
      final cells = name.length == 1 ? 1 : 2;
      final cell = stamp / cells;
      for (var i = 0; i < name.length; i++) {
        final painter = _text(name[i], cell * 0.78, const Color(0xFFFFF4E8), Type.title);
        final column = cells == 1 ? 0 : 1 - i ~/ 2;
        final row = cells == 1 ? 0 : i % 2;
        final wide = name.length == 2 && cells == 2;
        final center = wide
            ? Offset(seal.center.dx, seal.top + cell * (i + 0.5))
            : Offset(seal.left + cell * (column + 0.5), seal.top + cell * (row + 0.5));
        painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
      }
    } else {
      final painter = _text('$number', stamp * 0.5, const Color(0xFFFFF4E8), Type.title);
      painter.paint(canvas, seal.center - Offset(painter.width / 2, painter.height / 2));
    }
    if (book.author.isNotEmpty) {
      paintVertical(
        canvas,
        Rect.fromLTWH(w * 0.135, h * 0.08, w * 0.09, h * 0.5),
        book.author,
        Type.title.copyWith(color: _dye.print.withValues(alpha: 0.72)),
        maxSize: w * 0.052,
        minSize: w * 0.03,
      );
    }
  }

  /// A specimen from a catalogue: a printed panel framed by paper, with its
  /// number and code in the margins.
  void _paintCatalogue(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = _dye.paper);
    final margin = w * 0.078;
    const ink = Color(0xFF26241F);
    final small = Type.code.copyWith(letterSpacing: w * 0.0016);
    final line = w * 0.047;
    _text(code, line, ink, small).paint(canvas, Offset(margin, margin));
    final format = _text(book.format, line, ink.withValues(alpha: 0.5), small);
    format.paint(canvas, Offset(w - margin - format.width, margin));
    final bottom = _text(serial, line, ink, small);
    bottom.paint(canvas, Offset(margin, h - margin - bottom.height));
    canvas.drawCircle(
      Offset(w - margin - w * 0.022, h - margin - bottom.height / 2),
      w * 0.021,
      Paint()..color = _dye.accent,
    );

    final panel = Rect.fromLTRB(margin, margin + w * 0.115, w - margin, h - margin - w * 0.115);
    final shape = RRect.fromRectAndRadius(panel, Radius.circular(w * 0.012));
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(panel, Paint()..color = _dye.cloth);
    _paintMotif(canvas, panel, 0.52);
    canvas.restore();

    final inner = panel.deflate(w * 0.075);
    final length = book.title.characters.length;
    final titleSize =
        w *
        (length > 24
            ? 0.076
            : length > 12
            ? 0.092
            : 0.112);
    final title = TextPainter(
      text: TextSpan(
        text: book.title,
        style: Type.title.copyWith(
          color: _dye.print,
          fontSize: titleSize,
          letterSpacing: titleSize * 0.03,
          locale: glyphLocale,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 5,
      ellipsis: '…',
    )..layout(maxWidth: inner.width);
    title.paint(canvas, inner.topLeft);
    if (book.author.isNotEmpty) {
      final author = TextPainter(
        text: TextSpan(
          text: book.author,
          style: Type.base.copyWith(
            color: _dye.print.withValues(alpha: 0.76),
            fontSize: w * 0.05,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: inner.width);
      author.paint(canvas, Offset(inner.left, inner.bottom - author.height));
    }
  }

  TextPainter _text(String text, double size, Color color, TextStyle style) => TextPainter(
    text: TextSpan(
      text: text,
      style: style.copyWith(color: color, fontSize: size, locale: glyphLocale),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  // ---------------------------------------------------------------- motifs

  void _paintMotif(Canvas canvas, Rect area, double strength) {
    final random = Random(_seed);
    final w = area.width;
    final h = area.height;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(0.6, w * 0.0062)
      ..color = _dye.print.withValues(alpha: 0.42 * strength + 0.06);
    final fill = Paint()..color = _dye.accent.withValues(alpha: 0.95);
    canvas.save();
    canvas.translate(area.left, area.top);
    switch (_motif) {
      case 0: // Overlapping waves
        final radius = w * 0.135;
        for (var row = 0; row < 7; row++) {
          final y = h - (6 - row) * radius * 0.52 + radius * 0.2;
          for (var x = -1.0 + (row.isOdd ? 0.5 : 0); x < w / radius / 2 + 1; x++) {
            final center = Offset(x * radius * 2, y);
            canvas.drawCircle(center, radius, Paint()..color = _dye.cloth);
            for (final part in [0.97, 0.70, 0.43]) {
              canvas.drawCircle(center, radius * part, stroke);
            }
          }
        }
      case 1: // Hills and a low sun
        canvas.drawCircle(
          Offset(w * (0.60 + 0.16 * random.nextDouble()), h * 0.52),
          w * 0.125,
          fill,
        );
        for (var i = 0; i < 4; i++) {
          final path = Path()..moveTo(0, h);
          final base = h * (0.60 + 0.105 * i);
          final a = random.nextDouble() * 6;
          for (var x = 0.0; x <= 1.0001; x += 0.05) {
            path.lineTo(
              w * x,
              base - h * 0.055 * (sin(x * (4.2 + i) + a) + 0.55 * sin(x * (9.4 + 2 * i) + a * 2)),
            );
          }
          path
            ..lineTo(w, h)
            ..close();
          canvas.drawPath(
            path,
            Paint()
              ..color = Color.lerp(_dye.cloth, _dye.print, (0.30 - 0.075 * i) * (0.5 + strength))!,
          );
        }
      case 2: // The moon over water
        final center = Offset(w * 0.58, h * 0.50);
        canvas.drawCircle(center, w * 0.20, fill);
        for (var i = 0; i < 11; i++) {
          final y = h * (0.66 + 0.030 * i);
          final reach = w * (0.10 + 0.34 * random.nextDouble());
          final x = center.dx + w * 0.12 * (random.nextDouble() - 0.5);
          canvas.drawLine(Offset(x - reach, y), Offset(x + reach, y), stroke);
        }
      case 3: // Slanting rain
        for (var i = 0; i < 46; i++) {
          final from = Offset(random.nextDouble() * w * 1.2, random.nextDouble() * h);
          final length = h * (0.05 + 0.11 * random.nextDouble());
          canvas.drawLine(from, from + Offset(-length * 0.24, length), stroke);
        }
        canvas.drawCircle(Offset(w * 0.24, h * 0.80), w * 0.045, fill);
      case 4: // Bamboo
        for (var i = 0; i < 4; i++) {
          final x = w * (0.14 + 0.24 * i + 0.08 * random.nextDouble());
          final lean = w * 0.05 * (random.nextDouble() - 0.5);
          final thick = w * (0.018 + 0.016 * random.nextDouble());
          final stem = Paint()
            ..color = _dye.print.withValues(alpha: 0.16 + 0.22 * strength)
            ..strokeWidth = thick;
          for (var y = h * 0.34; y < h; y += h * 0.155) {
            canvas.drawLine(Offset(x + lean * (1 - y / h), y), Offset(x, y + h * 0.145), stem);
          }
          for (var leaf = 0; leaf < 5; leaf++) {
            final at = Offset(x, h * (0.36 + 0.13 * leaf + 0.05 * random.nextDouble()));
            final side = random.nextBool() ? 1.0 : -1.0;
            final length = w * (0.13 + 0.07 * random.nextDouble());
            canvas.save();
            canvas.translate(at.dx, at.dy);
            canvas.rotate(side * (0.45 + 0.6 * random.nextDouble()) + (side < 0 ? pi : 0));
            canvas.drawPath(
              Path()
                ..moveTo(0, 0)
                ..quadraticBezierTo(length * 0.45, -length * 0.13, length, 0)
                ..quadraticBezierTo(length * 0.45, length * 0.10, 0, 0),
              Paint()..color = _dye.print.withValues(alpha: 0.22 + 0.24 * strength),
            );
            canvas.restore();
          }
        }
        canvas.drawCircle(Offset(w * 0.80, h * 0.46), w * 0.055, fill);
      case 5: // A lattice window
        final cell = w / 5;
        for (var row = -1; row < h / cell + 1; row++) {
          for (var column = -1; column < 6; column++) {
            final o = Offset(column * cell, row * cell);
            canvas.drawRect(o & Size.square(cell), stroke);
            canvas.drawRect((o & Size.square(cell)).deflate(cell * 0.22), stroke);
            canvas.drawLine(o, o + Offset(cell * 0.22, cell * 0.22), stroke);
            canvas.drawLine(o + Offset(cell, cell), o + Offset(cell * 0.78, cell * 0.78), stroke);
          }
        }
        canvas.drawCircle(Offset(w * 0.32, h * 0.70), w * 0.17, Paint()..color = _dye.cloth);
        canvas.drawCircle(Offset(w * 0.32, h * 0.70), w * 0.17, stroke);
        canvas.drawCircle(Offset(w * 0.32, h * 0.70), w * 0.075, fill);
      case 6: // Growth rings
        final center = Offset(w * (0.68 + 0.25 * random.nextDouble()), h * 0.80);
        final a = random.nextDouble() * 6;
        for (var i = 1; i < 17; i++) {
          final path = Path();
          for (var s = 0; s <= 48; s++) {
            final angle = s / 48 * 2 * pi;
            final radius =
                w *
                0.054 *
                i *
                (1 + 0.055 * sin(angle * 3 + a) + 0.03 * sin(angle * 5 + a * 2 + i * 0.2));
            final at = center + Offset(cos(angle), sin(angle)) * radius;
            s == 0 ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
          }
          canvas.drawPath(path, stroke);
        }
        canvas.drawCircle(center, w * 0.034, fill);
      default: // Rays
        final center = Offset(w * 0.5, h * 0.98);
        for (var i = 0; i < 41; i++) {
          final angle = -pi * i / 40;
          final way = Offset(cos(angle), sin(angle));
          canvas.drawLine(
            center + way * w * 0.27,
            center + way * w * (0.44 + 0.13 * (i % 3)),
            stroke,
          );
        }
        canvas.drawCircle(center, w * 0.20, fill);
    }
    canvas.restore();
  }
}

extension on Rect {
  Rect deflateBy(EdgeInsets insets) => insets.deflateRect(this);
}

/// The soft light and the crease of the hinge that make a flat cover look
/// bound.
void paintCoverLight(Canvas canvas, Rect area) {
  canvas.drawRect(
    area,
    Paint()
      ..shader = ui.Gradient.linear(
        area.centerLeft,
        area.centerRight,
        const [
          Color(0x47000000),
          Color(0x38FFFFFF),
          Color(0x17000000),
          Color(0x00000000),
          Color(0x00000000),
          Color(0x12000000),
        ],
        const [0, 0.017, 0.040, 0.085, 0.97, 1],
      ),
  );
}

/// The front of a book: its picture, or the design drawn for it.
class CoverArt extends StatelessWidget {
  const CoverArt({super.key, required this.book, required this.number, this.radius = 5});

  final Book book;
  final int number;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.horizontal(
      left: Radius.circular(radius * 0.4),
      right: Radius.circular(radius),
    ),
    child: RepaintBoundary(
      child: ListenableBuilder(
        listenable: CoverImages.instance,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _CoverPainter(
            CoverDesign(book, number),
            CoverImages.instance.of(book),
            glyphLocale,
          ),
        ),
      ),
    ),
  );
}

class _CoverPainter extends CustomPainter {
  _CoverPainter(this.design, this.image, this.locale);

  final CoverDesign design;
  final ui.Image? image;
  final Locale locale;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    if (image case final image?) {
      paintImage(
        canvas: canvas,
        rect: area,
        image: image,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
      );
    } else {
      design.paint(canvas, size);
    }
    paintCoverLight(canvas, area);
  }

  @override
  bool shouldRepaint(_CoverPainter old) =>
      old.image != image ||
      old.locale != locale ||
      old.design.number != design.number ||
      old.design.book.title != design.book.title ||
      old.design.book.author != design.book.author;
}
