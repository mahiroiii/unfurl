import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../look/icon.dart';
import '../look/palette.dart';
import '../look/strings.dart';
import '../look/type.dart';
import '../native.dart';
import '../ui/controls.dart';

String progressText(Book book) => book.finished
    ? Term.finished.text
    : book.progress > 0
    ? Term.readPercent({'p': formatPercent(book.progress)})
    : Term.notStarted.text;

/// Title, author and progress of the book pulled out of the shelf. Its lines
/// follow the shelf: they leave to one side and arrive from the other.
class BookPanel extends StatefulWidget {
  const BookPanel({
    super.key,
    required this.book,
    required this.number,
    required this.position,
    required this.onOpen,
    required this.onMore,
  });

  final Book book;
  final int number;

  /// Its place on the shelf, which tells which way to move.
  final int position;
  final ValueChanged<Book> onOpen;
  final ValueChanged<Book> onMore;

  @override
  State<BookPanel> createState() => _BookPanelState();
}

class _BookPanelState extends State<BookPanel> with SingleTickerProviderStateMixin {
  late final _change = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
    value: 1,
  );
  late BookPanel _shown = widget;
  BookPanel? _leaving;
  int _way = 1;

  @override
  void didUpdateWidget(BookPanel old) {
    super.didUpdateWidget(old);
    if (old.book.id != widget.book.id) {
      _leaving = _change.value > 0.35 ? _shown : _leaving;
      _way = widget.position >= old.position ? 1 : -1;
      _change.forward(from: 0);
    }
    _shown = widget;
  }

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: 134,
        child: AnimatedBuilder(
          animation: _change,
          builder: (context, _) => Stack(
            fit: StackFit.expand,
            children: [
              if (_leaving case final leaving? when _change.value < 0.45)
                _lines(leaving, 1 - _change.value / 0.45, leaving: true),
              _lines(_shown, _change.value, leaving: false),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: PillButton(
              text: widget.book.progress > 0 ? Term.continueReading.text : Term.startReading.text,
              icon: Glyph.open,
              height: 52,
              onTap: () => widget.onOpen(widget.book),
            ),
          ),
          const SizedBox(width: 10),
          RoundButton(
            icon: Glyph.more,
            label: Term.more.text,
            size: 52,
            onTap: () => widget.onMore(widget.book),
          ),
        ],
      ),
    ],
  );

  Widget _lines(BookPanel panel, double t, {required bool leaving}) {
    final palette = Palette.of(context);
    final book = panel.book;
    Widget line(int index, Widget child) {
      final start = leaving ? 0.0 : 0.10 * index;
      final amount = Curves.easeOutCubic.transform(((t - start) / (1 - start)).clamp(0.0, 1.0));
      final shift = (1 - amount) * (leaving ? -18.0 : 26.0 + 6 * index) * _way;
      return Opacity(
        opacity: amount,
        child: Transform.translate(offset: Offset(shift, 0), child: child),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        line(
          0,
          Text(
            'NO.${'${panel.number}'.padLeft(3, '0')}  ${book.format}',
            style: Type.code.copyWith(color: palette.text3),
          ),
        ),
        const SizedBox(height: 7),
        line(
          1,
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Type.title.copyWith(fontSize: 23),
          ),
        ),
        const SizedBox(height: 3),
        line(
          2,
          Text(
            book.author.isEmpty ? ' ' : book.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 14, color: palette.text2),
          ),
        ),
        const SizedBox(height: 10),
        line(
          3,
          Row(
            children: [
              SizedBox(
                width: 104,
                height: 4,
                child: CustomPaint(
                  painter: _ProgressPainter(
                    book.progress * (leaving ? 1 : Curves.easeOut.transform(t)),
                    palette.fill2,
                    palette.accent,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                progressText(book),
                style: Type.small
                    .merge(Type.numbers)
                    .copyWith(fontWeight: FontWeight.w500, color: palette.text2),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProgressPainter extends CustomPainter {
  _ProgressPainter(this.value, this.track, this.fill);

  final double value;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, radius), Paint()..color = track);
    if (value > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, (size.width * value).clamp(size.height, size.width), size.height),
          radius,
        ),
        Paint()..color = fill,
      );
    }
  }

  @override
  bool shouldRepaint(_ProgressPainter old) =>
      old.value != value || old.fill != fill || old.track != track;
}

/// Where the panel sits: under the shelf, or beside it on a wide screen.
class PanelPlace extends StatelessWidget {
  const PanelPlace({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final insets = Native.instance.insets.value;
      final wide = box.maxWidth > box.maxHeight * 1.1;
      return Align(
        alignment: wide ? Alignment.centerRight : Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            wide ? 8 : insets.left + 24,
            0,
            insets.right + 24,
            insets.bottom + (wide ? 0 : 20),
          ),
          child: SizedBox(
            width: wide ? (box.maxWidth * 0.42).clamp(0, 340).toDouble() : null,
            child: child,
          ),
        ),
      );
    },
  );
}
