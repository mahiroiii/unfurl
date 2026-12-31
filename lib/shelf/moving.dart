import 'dart:math';

import 'package:flutter/widgets.dart';

import '../data/migration.dart';
import '../look/icon.dart';
import '../look/palette.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../ui/controls.dart';

/// Shown while the library of version 2 moves over: books hop from one side
/// to the other as the work goes on.
class MovingView extends StatefulWidget {
  const MovingView({super.key, required this.migration, required this.onRetry});

  final Migration migration;
  final VoidCallback onRetry;

  @override
  State<MovingView> createState() => _MovingViewState();
}

class _MovingViewState extends State<MovingView> with SingleTickerProviderStateMixin {
  late final _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))
    ..repeat();

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.migration,
    builder: (context, _) {
      final palette = Palette.of(context);
      final migration = widget.migration;
      final stopped =
          migration.state == MoveState.needsSpace || migration.state == MoveState.failed;
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 44),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 240,
                height: 130,
                child: CustomPaint(
                  painter: _HopPainter(_hop, palette, migration.fraction, moving: !stopped),
                ),
              ),
              const SizedBox(height: 26),
              Text(Term.moving.text, style: Type.title.copyWith(fontSize: 23)),
              const SizedBox(height: 10),
              Text(
                switch (migration.state) {
                  MoveState.needsSpace => Term.movingSpace({'s': formatSize(migration.needed)}),
                  MoveState.failed => Term.movingFailed.text,
                  _ => Term.movingHint.text,
                },
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, height: 1.65, color: palette.text2),
              ),
              const SizedBox(height: 24),
              if (stopped)
                PillButton(text: Term.retry.text, icon: Glyph.reset, onTap: widget.onRetry)
              else ...[
                TweenAnimationBuilder<double>(
                  tween: Tween(end: migration.fraction),
                  duration: const Duration(milliseconds: 260),
                  builder: (context, value, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      width: 210,
                      height: 5,
                      child: Stack(
                        children: [
                          ColoredBox(color: palette.fill2, child: const SizedBox.expand()),
                          FractionallySizedBox(
                            widthFactor: value.clamp(0.0, 1.0),
                            child: ColoredBox(
                              color: palette.accent,
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 11),
                Text(
                  migration.count == 0
                      ? ' '
                      : '${migration.index} / ${migration.count}   ${migration.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Type.small.merge(Type.numbers).copyWith(color: palette.text3),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _HopPainter extends CustomPainter {
  _HopPainter(this.time, this.palette, this.fraction, {required this.moving})
    : super(repaint: time);

  final Animation<double> time;
  final Palette palette;
  final double fraction;
  final bool moving;

  static const _colors = [
    Color(0xFFD15B40), Color(0xFF1F3552), Color(0xFFDFC98F), //
    Color(0xFF4F7F79), Color(0xFF6A262B), Color(0xFFCFDEE1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final floor = size.height - 14;
    void book(double x, double y, int i, double turn) {
      final height = 52.0 + (i * 37 % 14);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(turn);
      final area = Rect.fromLTWH(-6.5, -height, 13, height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(area, const Radius.circular(2)),
        Paint()..color = _colors[i % _colors.length],
      );
      canvas.drawRect(
        Rect.fromLTWH(-6.5, -height + 8, 13, 2),
        Paint()..color = const Color(0x8CFFFFFF),
      );
      canvas.restore();
    }

    canvas.drawLine(
      Offset(10, floor),
      Offset(size.width - 10, floor),
      Paint()
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = palette.text3.withValues(alpha: 0.5),
    );
    const total = 6;
    final arrived = (fraction * total).floor().clamp(0, total - 1);
    for (var i = 0; i < total; i++) {
      final from = 24 + 15.0 * (total - 1 - i);
      final to = size.width - 24 - 15.0 * i;
      if (i < arrived) {
        book(to, floor, i, 0);
      } else if (i > arrived || !moving) {
        book(from, floor, i, 0);
      } else {
        final t = Curves.easeInOut.transform(time.value);
        book(from + (to - from) * t, floor - 62 * sin(t * pi), i, 2 * pi * t);
      }
    }
  }

  @override
  bool shouldRepaint(_HopPainter old) =>
      old.fraction != fraction || old.moving != moving || old.palette != palette;
}
