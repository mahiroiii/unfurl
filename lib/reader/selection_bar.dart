import 'dart:math';

import 'package:flutter/widgets.dart';

import '../engine.dart';
import '../look/icon.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../ui/controls.dart';
import '../ui/cover_region.dart';

/// The toolbar over selected text. In plain-text books it sets and cancels
/// chapter headings.
class SelectionBar extends StatefulWidget {
  const SelectionBar({
    super.key,
    required this.selection,
    required this.isText,
    required this.onSet,
    required this.onDrop,
    required this.onCopy,
  });

  final Selection selection;

  /// Whether the book is plain text, whose headings can be corrected.
  final bool isText;
  final ValueChanged<Passage> onSet;
  final void Function(int start, String title) onDrop;
  final ValueChanged<String> onCopy;

  @override
  State<SelectionBar> createState() => _SelectionBarState();
}

class _SelectionBarState extends State<SelectionBar> with SingleTickerProviderStateMixin {
  late final _in = AnimationController.unbounded(vsync: this, value: 0)..spring(1, Springs.bouncy);

  static const _height = 54.0;

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final selection = widget.selection;
    final screen = MediaQuery.sizeOf(context);
    final box =
        selection.box ?? Rect.fromCenter(center: screen.center(Offset.zero), width: 1, height: 1);
    final heading = widget.isText ? selection.heading : null;
    final passage = widget.isText && heading == null ? selection.passage : null;
    final usable = passage?.check == 'ok';
    // What would become the title, when that is not simply what is selected.
    final title = heading?.title ?? (usable ? passage!.title : null);
    final note = passage?.check == 'long' ? Term.tooLong.text : title;
    final tall = _height + (note != null ? 30 : 0);
    final above = box.top - tall - 18 > 40;
    // Below the selection there are its handles to keep clear of.
    final top = above ? box.top - tall - 14 : min(box.bottom + 40, screen.height - tall - 60);

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      top: top,
      left: 0,
      right: 0,
      child: Center(
        child: AnimatedBuilder(
          animation: _in,
          builder: (context, child) => Opacity(
            opacity: _in.value.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 0.82 + 0.18 * _in.value,
              alignment: Alignment(((box.center.dx / screen.width) * 2 - 1) * 0.8, above ? 1 : -1),
              child: child,
            ),
          ),
          child: CoverRegion(
            child: Container(
              constraints: BoxConstraints(maxWidth: screen.width - 40),
              decoration: BoxDecoration(
                color: palette.primary,
                borderRadius: BorderRadius.circular(20),
                boxShadow: const [
                  BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 8)),
                ],
              ),
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (note != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                        child: Text(
                          note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: (title != null ? Type.title : Type.small).copyWith(
                            fontSize: title != null ? 13.5 : 12.5,
                            height: 1.35,
                            color: palette.onPrimary.withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                    SizedBox(
                      height: _height,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (heading != null)
                            _action(
                              Glyph.dropHeading,
                              Term.dropHeading.text,
                              () => widget.onDrop(heading.start, heading.title),
                              strong: true,
                            )
                          else if (passage != null)
                            _action(
                              Glyph.addHeading,
                              Term.setHeading.text,
                              usable ? () => widget.onSet(passage) : null,
                              strong: true,
                            ),
                          _action(Glyph.copy, Term.copy.text, () => widget.onCopy(selection.text)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _action(Glyph icon, String text, VoidCallback? onTap, {bool strong = false}) {
    final palette = Palette.of(context);
    final ink = strong
        ? (palette.dark ? const Color(0xFFB8452C) : const Color(0xFFFFA58B))
        : palette.onPrimary;
    return Pressable(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? 0.38 : 1,
        child: Container(
          height: _height,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              LineIcon(icon, size: 18, color: ink),
              const SizedBox(width: 8),
              Text(
                text,
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A seal pressed onto the page as a passage becomes a chapter.
class Stamp extends StatefulWidget {
  const Stamp({super.key, required this.at, required this.onDone});

  final Offset at;
  final VoidCallback onDone;

  @override
  State<Stamp> createState() => _StampState();
}

class _StampState extends State<Stamp> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
    left: widget.at.dx - 60,
    top: widget.at.dy - 60,
    width: 120,
    height: 120,
    child: IgnorePointer(child: CustomPaint(painter: _StampPainter(_controller))),
  );
}

class _StampPainter extends CustomPainter {
  _StampPainter(this.time) : super(repaint: time);

  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final press = Curves.easeInCubic.transform((t / 0.20).clamp(0.0, 1.0));
    final leave = Curves.easeIn.transform(((t - 0.68) / 0.32).clamp(0.0, 1.0));
    final after = ((t - 0.20) / 0.35).clamp(0.0, 1.0);
    final centre = size.center(Offset.zero);
    // A ring of ink spreads where it lands.
    if (after > 0 && after < 1) {
      canvas.drawCircle(
        centre,
        24 + 30 * Curves.easeOut.transform(after),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * (1 - after)
          ..color = const Color(0xFFC23B2A).withValues(alpha: 0.5 * (1 - after)),
      );
    }
    final alpha = (press * (1 - leave)).clamp(0.0, 1.0);
    if (alpha <= 0) return;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.rotate(-0.10);
    final recoil = 0.07 * sin(after * pi) * (1 - after);
    canvas.scale(2.3 - 1.3 * press + recoil + 0.05 * leave);
    final area = Rect.fromCenter(center: Offset.zero, width: 46, height: 46);
    canvas.drawRRect(
      RRect.fromRectAndRadius(area, const Radius.circular(7)),
      Paint()..color = const Color(0xFFC23B2A).withValues(alpha: 0.94 * alpha),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(area.deflate(3.4), const Radius.circular(4.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = const Color(0xFFFFF3E6).withValues(alpha: 0.85 * alpha),
    );
    final text = TextPainter(
      text: TextSpan(
        text: '章',
        style: Type.title.copyWith(
          fontSize: 27,
          height: 1.1,
          color: const Color(0xFFFFF3E6).withValues(alpha: alpha),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StampPainter old) => false;
}
