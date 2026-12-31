import 'dart:math';

import 'package:flutter/widgets.dart';

/// Whether a character stands upright in a vertical line, as Chinese does;
/// Latin letters lie on their side.
bool _upright(int rune) =>
    (rune >= 0x2E80 && rune <= 0x9FFF) ||
    (rune >= 0xAC00 && rune <= 0xD7AF) ||
    (rune >= 0xF900 && rune <= 0xFAFF) ||
    (rune >= 0xFF01 && rune <= 0xFF5E) ||
    rune >= 0x20000;

// Brackets, dashes and ellipses turn with the line.
const _turned = '（）《》〈〉「」『』【】〔〕—…～：；()<>[]{}~-–';
// Commas and stops sit in the upper right of their square.
const _raised = '，。、';

class _Piece {
  _Piece(this.painter, {required this.turned, required this.raised, required this.length});

  final TextPainter painter;
  final bool turned;
  final bool raised;
  final double length;
}

/// A line of text running down the page.
class VerticalText {
  VerticalText(String text, TextStyle style, {double spacing = 0}) {
    final size = style.fontSize!;
    TextPainter lay(String part) => TextPainter(
      text: TextSpan(text: part, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    var latin = StringBuffer();
    void flush() {
      if (latin.isEmpty) return;
      final painter = lay(latin.toString());
      _pieces.add(_Piece(painter, turned: true, raised: false, length: painter.width + spacing));
      latin = StringBuffer();
    }

    for (final character in text.characters) {
      final rune = character.runes.first;
      if (_turned.contains(character) && _upright(rune) || rune == 0x2014 || rune == 0x2026) {
        flush();
        final painter = lay(character);
        _pieces.add(_Piece(painter, turned: true, raised: false, length: painter.width + spacing));
      } else if (_upright(rune)) {
        flush();
        final raised = _raised.contains(character);
        _pieces.add(
          _Piece(
            lay(character),
            turned: false,
            raised: raised,
            length: (raised ? size * 0.6 : size * 1.02) + spacing,
          ),
        );
      } else {
        latin.write(character);
      }
    }
    flush();
    _size = size;
    this.spacing = spacing;
  }

  final List<_Piece> _pieces = [];
  late final double _size;
  late final double spacing;

  double get length => max(0, _pieces.fold(0.0, (sum, piece) => sum + piece.length) - spacing);

  /// Paints the line down from [top], cutting it off with dots at [limit].
  void paint(Canvas canvas, Offset top, {double limit = double.infinity}) {
    var y = top.dy;
    final end = top.dy + limit;
    for (final piece in _pieces) {
      if (y + piece.length - spacing > end + 0.5) {
        final dots = Paint()..color = piece.painter.text!.style!.color!.withValues(alpha: 0.7);
        for (var i = 0; i < 3 && y + i * _size * 0.2 < end; i++) {
          canvas.drawCircle(Offset(top.dx, y + _size * 0.12 + i * _size * 0.2), _size * 0.05, dots);
        }
        return;
      }
      final painter = piece.painter;
      canvas.save();
      if (piece.turned) {
        canvas.translate(top.dx, y);
        canvas.rotate(pi / 2);
        painter.paint(canvas, Offset(0, -painter.height / 2));
      } else {
        canvas.translate(
          top.dx - painter.width / 2 + (piece.raised ? _size * 0.6 : 0),
          y + (_size - painter.height) / 2 - (piece.raised ? _size * 0.55 : 0),
        );
        painter.paint(canvas, Offset.zero);
      }
      canvas.restore();
      y += piece.length;
    }
  }

  void dispose() {
    for (final piece in _pieces) {
      piece.painter.dispose();
    }
  }
}

/// Paints [text] down the middle of [area] at the largest size up to
/// [maxSize] that fits it in at most [columns] lines, read right to left.
void paintVertical(
  Canvas canvas,
  Rect area,
  String text,
  TextStyle style, {
  required double maxSize,
  double minSize = 6,
  int columns = 1,
  double spacing = 0.12,
  bool center = false,
}) {
  final characters = text.characters.toList();
  for (var size = maxSize; ; size *= 0.92) {
    final last = size * 0.92 < minSize;
    for (var count = 1; count <= columns; count++) {
      if (count * size * 1.25 > area.width + 0.5 && count > 1) break;
      final lines = <VerticalText>[];
      final each = (characters.length / count).ceil();
      for (var i = 0; i < characters.length; i += each) {
        lines.add(
          VerticalText(
            characters.sublist(i, min(i + each, characters.length)).join(),
            style.copyWith(fontSize: size, height: 1.2),
            spacing: size * spacing,
          ),
        );
      }
      final longest = lines.fold(0.0, (best, line) => max(best, line.length));
      if (longest <= area.height || (last && count == columns)) {
        final gap = size * 1.25;
        final top = center ? area.top + max(0, (area.height - longest) / 2) : area.top;
        for (var i = 0; i < lines.length; i++) {
          final x = area.center.dx + (lines.length - 1) * gap / 2 - i * gap;
          lines[i].paint(canvas, Offset(x, top), limit: area.bottom - top);
        }
        for (final line in lines) {
          line.dispose();
        }
        return;
      }
      for (final line in lines) {
        line.dispose();
      }
    }
  }
}
