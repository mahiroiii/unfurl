import 'package:flutter/widgets.dart';

import '../look/motion.dart';
import '../look/palette.dart';
import '../native.dart';
import 'back.dart';

enum SheetSide { bottom, left }

/// A sheet from the bottom edge, or a drawer from the left. It follows the
/// finger, closes from the scrim, the back gesture or a flick, and stays built
/// only while it is on screen.
class Sheet extends StatefulWidget {
  const Sheet({
    super.key,
    required this.open,
    required this.onClose,
    required this.builder,
    this.side = SheetSide.bottom,
    this.dim = 0.42,
    this.maxHeight = 0.88,
    this.label,
    this.onProgress,
  });

  final bool open;
  final VoidCallback onClose;
  final WidgetBuilder builder;
  final SheetSide side;

  /// How dark the scrim gets.
  final double dim;

  /// At most this fraction of the screen's height, unless it is a low one.
  final double maxHeight;
  final String? label;

  /// Told how far the sheet is open while it moves.
  final ValueChanged<double>? onProgress;

  @override
  State<Sheet> createState() => _SheetState();
}

class _SheetState extends State<Sheet> with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController.unbounded(vsync: this, value: 0)
    ..addListener(() => widget.onProgress?.call(_open.value.clamp(0.0, 1.0)));
  final _panel = GlobalKey();
  bool _built = false;
  bool _pulling = false;

  bool get _vertical => widget.side == SheetSide.bottom;

  @override
  void initState() {
    super.initState();
    if (widget.open) _show();
  }

  @override
  void didUpdateWidget(Sheet old) {
    super.didUpdateWidget(old);
    if (old.open == widget.open) return;
    widget.open ? _show() : _hide();
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _show() {
    _built = true;
    _open.spring(1, Springs.sheet);
  }

  void _hide() {
    _open.spring(0, Springs.sheet).whenComplete(() {
      if (mounted && !widget.open) setState(() => _built = false);
    });
  }

  double get _extent {
    final size = (_panel.currentContext?.findRenderObject() as RenderBox?)?.size;
    return (_vertical ? size?.height : size?.width) ?? 400;
  }

  /// [distance] is positive towards closing.
  void _drag(double distance) {
    var next = _open.value - distance / _extent;
    // Pulling past fully open meets resistance.
    if (next > 1) next = 1 + (next - 1) * 0.15;
    _open.value = next.clamp(0.0, 1.04);
  }

  void _release(double velocity) {
    if (!widget.open) return;
    if (velocity > 700 || (_open.value < 0.62 && velocity > -300)) {
      widget.onClose();
    } else {
      _open.spring(1, Springs.sheet, velocity: -velocity / _extent);
    }
  }

  /// A list inside pulls the sheet down once it is at its top.
  bool _onScroll(ScrollNotification scroll) {
    if (!_vertical || scroll.metrics.axis != Axis.vertical) return false;
    if (scroll is OverscrollNotification && scroll.dragDetails != null && scroll.overscroll < 0) {
      _pulling = true;
      _drag(-scroll.overscroll);
    } else if (scroll is ScrollEndNotification && _pulling) {
      _pulling = false;
      _release(scroll.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (!_built) return const SizedBox.shrink();
    final palette = Palette.of(context);
    final screen = MediaQuery.sizeOf(context);
    final insets = Native.instance.insets.value;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final radius = _vertical
        ? const BorderRadius.vertical(top: Radius.circular(28))
        : const BorderRadius.horizontal(right: Radius.circular(26));
    void moved(DragUpdateDetails details) =>
        _drag(_vertical ? details.delta.dy : -details.delta.dx);
    void ended(DragEndDetails details) {
      final speed = details.velocity.pixelsPerSecond;
      _release(_vertical ? speed.dy : -speed.dx);
    }

    final panel = GestureDetector(
      onVerticalDragUpdate: _vertical ? moved : null,
      onVerticalDragEnd: _vertical ? ended : null,
      onVerticalDragCancel: _vertical ? () => _release(0) : null,
      onHorizontalDragUpdate: _vertical ? null : moved,
      onHorizontalDragEnd: _vertical ? null : ended,
      onHorizontalDragCancel: _vertical ? null : () => _release(0),
      child: Container(
        key: _panel,
        width: _vertical ? double.infinity : (screen.width * 0.86).clamp(0, 400).toDouble(),
        constraints: _vertical
            ? BoxConstraints(
                maxWidth: 560,
                maxHeight: screen.height * (screen.height < 520 ? 0.92 : widget.maxHeight),
              )
            : null,
        padding: _vertical
            ? EdgeInsets.only(bottom: keyboard > 0 ? keyboard : insets.bottom)
            : EdgeInsets.only(top: insets.top, bottom: insets.bottom, left: insets.left),
        decoration: BoxDecoration(
          color: palette.sheet,
          borderRadius: radius,
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 44)],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: _vertical ? MainAxisSize.min : MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_vertical)
              Center(
                child: Container(
                  width: 38,
                  height: 5,
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  decoration: BoxDecoration(
                    color: palette.text3.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            Flexible(
              fit: _vertical ? FlexFit.loose : FlexFit.tight,
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: ScrollConfiguration(
                  behavior: const _SheetScroll(),
                  child: widget.builder(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return BackHandler(
      active: widget.open,
      onBack: widget.onClose,
      child: Semantics(
        scopesRoute: true,
        explicitChildNodes: true,
        namesRoute: true,
        label: widget.label,
        child: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              ignoring: !widget.open,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onClose,
                child: AnimatedBuilder(
                  animation: _open,
                  builder: (context, _) => ColoredBox(
                    color: Color.fromRGBO(6, 8, 14, widget.dim * _open.value.clamp(0.0, 1.0)),
                  ),
                ),
              ),
            ),
            Padding(
              // Held sideways, the cutout and the buttons are at the sides.
              padding: EdgeInsets.only(
                left: _vertical ? insets.left : 0,
                right: _vertical ? insets.right : 0,
              ),
              child: Align(
                alignment: _vertical ? Alignment.bottomCenter : Alignment.centerLeft,
                child: AnimatedBuilder(
                  animation: _open,
                  builder: (context, child) => FractionalTranslation(
                    translation: _vertical
                        ? Offset(0, 1 - _open.value.clamp(-0.05, 1.0))
                        : Offset(_open.value.clamp(-0.05, 1.0) - 1, 0),
                    child: child,
                  ),
                  child: panel,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lists stop at their ends, so that pulling further moves the sheet.
class _SheetScroll extends ScrollBehavior {
  const _SheetScroll();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
