import 'dart:math';

import 'package:flutter/widgets.dart';

import '../look/icon.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../ui/controls.dart';

/// An empty shelf: a scroll that unrolls, which is what the app is named for.
class EmptyShelf extends StatefulWidget {
  const EmptyShelf({super.key, required this.onImport});

  final VoidCallback onImport;

  @override
  State<EmptyShelf> createState() => _EmptyShelfState();
}

class _EmptyShelfState extends State<EmptyShelf> with TickerProviderStateMixin {
  late final _unroll = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..forward();
  late final _breathe = AnimationController(vsync: this, duration: const Duration(seconds: 5))
    ..repeat();

  @override
  void dispose() {
    _unroll.dispose();
    _breathe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 260,
              height: 170,
              child: CustomPaint(painter: _ScrollPainter(_unroll, _breathe, palette)),
            ),
            const SizedBox(height: 26),
            Appear(
              delay: const Duration(milliseconds: 520),
              child: Text(Term.emptyTitle.text, style: Type.title.copyWith(fontSize: 23)),
            ),
            const SizedBox(height: 8),
            Appear(
              delay: const Duration(milliseconds: 640),
              child: Text(
                Term.emptyHint.text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: palette.text2, height: 1.6),
              ),
            ),
            const SizedBox(height: 26),
            Appear(
              delay: const Duration(milliseconds: 780),
              child: PillButton(
                text: Term.importBooks.text,
                icon: Glyph.plus,
                onTap: widget.onImport,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A hand scroll between two rollers, with hills and a sun painted on it.
class _ScrollPainter extends CustomPainter {
  _ScrollPainter(this.unroll, this.breathe, this.palette)
    : super(repaint: Listenable.merge([unroll, breathe]));

  final Animation<double> unroll;
  final Animation<double> breathe;
  final Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final open = const Cubic(0.5, 0, 0.12, 1).transform(unroll.value);
    final sway = sin(breathe.value * 2 * pi);
    canvas.translate(0, 3 * sway);
    final half = 14 + (size.width / 2 - 26) * open;
    final centre = size.width / 2;
    final sheet = Rect.fromLTRB(centre - half, 18, centre + half, size.height - 18);
    canvas.drawRRect(
      RRect.fromRectAndRadius(sheet.shift(const Offset(0, 12)), const Radius.circular(6)),
      Paint()
        ..color = const Color(0x38000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.save();
    canvas.clipRect(sheet);
    canvas.drawRect(sheet, Paint()..color = const Color(0xFFF9F4E7));
    // The picture stays still while the paper unrolls over it.
    canvas.drawCircle(
      Offset(centre + 46, 66 + 2 * sway),
      17,
      Paint()..color = const Color(0xFFD15B40),
    );
    for (var i = 0; i < 4; i++) {
      final path = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width; x += 6) {
        final u = x / size.width * (5 + i) + i * 2.1 + 0.03 * sway * i;
        path.lineTo(x, 88 + i * 16 - 13 * sin(u) - 7 * sin(u * 2.3 + 1));
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = const Color(0xFF2F3B37).withValues(alpha: 0.13 + 0.13 * i),
      );
    }
    canvas.restore();
    for (final side in [-1.0, 1.0]) {
      final x = centre + side * half;
      final roller = Rect.fromCenter(
        center: Offset(x, size.height / 2),
        width: 15,
        height: size.height - 26,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(roller, const Radius.circular(5)),
        Paint()
          ..shader = LinearGradient(
            colors: const [Color(0xFFCFBE98), Color(0xFFF6EDD6), Color(0xFFB9A57B)],
          ).createShader(roller),
      );
      for (final end in [roller.top - 5, roller.bottom + 5]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x, end), width: 9, height: 13),
            const Radius.circular(3.5),
          ),
          Paint()..color = const Color(0xFF6A3A2A),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ScrollPainter old) => old.palette != palette;
}
