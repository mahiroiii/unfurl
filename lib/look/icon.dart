import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'glyphs.dart';

export 'glyphs.dart';

/// A stroked icon. Below 1, [drawn] shows it part way through being drawn.
class LineIcon extends StatelessWidget {
  const LineIcon(this.glyph, {super.key, this.size = 21, this.color, this.weight = 2, this.drawn});

  final Glyph glyph;
  final double size;
  final Color? color;
  final double weight;
  final Animation<double>? drawn;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _IconPainter(
      glyph,
      color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF000000),
      weight,
      drawn,
    ),
  );
}

final _paths = <Glyph, List<Path>>{};
final _lengths = <Glyph, List<ui.PathMetric>>{};

List<Path> _pathsOf(Glyph glyph) =>
    _paths[glyph] ??= [for (final stroke in glyph.strokes) parsePath(stroke)];

class _IconPainter extends CustomPainter {
  _IconPainter(this.glyph, this.color, this.weight, this.drawn) : super(repaint: drawn);

  final Glyph glyph;
  final Color color;
  final double weight;
  final Animation<double>? drawn;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = weight
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final amount = drawn?.value ?? 1;
    if (amount >= 1) {
      for (final path in _pathsOf(glyph)) {
        canvas.drawPath(path, paint);
      }
      return;
    }
    if (amount <= 0) return;
    final metrics = _lengths[glyph] ??= [
      for (final path in _pathsOf(glyph)) ...path.computeMetrics(),
    ];
    // The strokes start one after another and end together.
    for (var i = 0; i < metrics.length; i++) {
      final start = 0.45 * i / metrics.length;
      final part = Curves.easeInOut.transform(((amount - start) / (1 - start)).clamp(0.0, 1.0));
      if (part > 0) canvas.drawPath(metrics[i].extractPath(0, metrics[i].length * part), paint);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.glyph != glyph || old.color != color || old.weight != weight || old.drawn != drawn;
}

/// Reads the path data of an SVG `d` attribute.
Path parsePath(String data) {
  final path = Path();
  final tokens = RegExp(r'[a-zA-Z]|-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?')
      .allMatches(data)
      .map((m) => m[0]!)
      .toList();
  var i = 0;
  var command = '';
  var at = Offset.zero;
  var start = Offset.zero;
  Offset? control;
  double number() => double.parse(tokens[i++]);
  // Arc flags may be written without a space after them: "0 01-4" is "0 0 1 -4".
  bool flag() {
    final token = tokens[i];
    if (token.length > 1) {
      tokens[i] = token.substring(1);
      return token[0] == '1';
    }
    i++;
    return token == '1';
  }

  while (i < tokens.length) {
    if (RegExp('[a-zA-Z]').hasMatch(tokens[i])) command = tokens[i++];
    final relative = command == command.toLowerCase();
    final base = relative ? at : Offset.zero;
    Offset point() => base + Offset(number(), number());
    Offset? next;
    switch (command.toUpperCase()) {
      case 'M':
        at = start = point();
        path.moveTo(at.dx, at.dy);
        command = relative ? 'l' : 'L';
      case 'L':
        at = point();
        path.lineTo(at.dx, at.dy);
      case 'H':
        at = Offset(base.dx + number(), at.dy);
        path.lineTo(at.dx, at.dy);
      case 'V':
        at = Offset(at.dx, base.dy + number());
        path.lineTo(at.dx, at.dy);
      case 'C':
        final a = point();
        next = point();
        at = point();
        path.cubicTo(a.dx, a.dy, next.dx, next.dy, at.dx, at.dy);
      case 'S':
        final a = control == null ? at : at * 2 - control;
        next = point();
        at = point();
        path.cubicTo(a.dx, a.dy, next.dx, next.dy, at.dx, at.dy);
      case 'Q':
        next = point();
        at = point();
        path.quadraticBezierTo(next.dx, next.dy, at.dx, at.dy);
      case 'A':
        final radius = Radius.elliptical(number(), number());
        final turn = number();
        final large = flag();
        final clockwise = flag();
        at = point();
        path.arcToPoint(at, radius: radius, rotation: turn, largeArc: large, clockwise: clockwise);
      case 'Z':
        path.close();
        at = start;
      default:
        throw FormatException('Unknown path command', data);
    }
    control = next;
  }
  return path;
}
