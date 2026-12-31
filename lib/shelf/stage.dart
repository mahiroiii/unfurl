import 'dart:math';

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../look/motion.dart';
import '../look/scene.dart';
import '../native.dart';
import 'book_faces.dart';
import 'cover_images.dart';
import 'geometry.dart';
import 'shelf_painter.dart';

/// The shelf of books: drag to browse, tap a book to pull it out, tap it
/// again to open it. It also plays the opening and closing of a book.
class ShelfStage extends StatefulWidget {
  const ShelfStage({
    super.key,
    required this.books,
    required this.numbers,
    required this.scene,
    required this.tinted,
    required this.focusId,
    required this.onFocus,
    required this.onOpen,
    required this.onMore,
    required this.opening,
    required this.openingId,
    required this.page,
    required this.enabled,
    required this.shift,
    this.onFloor,
  });

  final List<Book> books;
  final Map<String, int> numbers;
  final Scene scene;
  final bool tinted;
  final String? focusId;
  final ValueChanged<String> onFocus;
  final ValueChanged<Book> onOpen;
  final ValueChanged<Book> onMore;
  final Animation<double> opening;
  final String? openingId;
  final FirstPage page;
  final bool enabled;

  /// Kept at the scroll position, for the backdrop to follow.
  final ValueNotifier<double> shift;

  /// Told where the floor is, as a fraction of the height.
  final ValueChanged<double>? onFloor;

  @override
  State<ShelfStage> createState() => _ShelfStageState();
}

class _ShelfStageState extends State<ShelfStage> with TickerProviderStateMixin {
  late final AnimationController _offset = AnimationController.unbounded(
    vsync: this,
    value: max(0, _indexOf(widget.focusId)).toDouble(),
  )..addListener(_onOffset);
  late final _lean = AnimationController.unbounded(vsync: this, value: 0);
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );
  final _faces = BookFaces();
  final _clock = Stopwatch()..start();

  int _centre = 0;
  double _last = 0;
  int _lastTime = 0;
  double _speed = 0;
  double? _dragFrom;
  double _dragged = 0;
  ShelfGeometry? _geometry;
  Object? _geometryKey;

  int _indexOf(String? id) => widget.books.indexWhere((book) => book.id == id);

  @override
  void initState() {
    super.initState();
    _centre = _offset.value.round();
    _last = _offset.value;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.shift.value = _offset.value;
      _entrance.forward();
    });
  }

  @override
  void didUpdateWidget(ShelfStage old) {
    super.didUpdateWidget(old);
    final count = widget.books.length;
    if (count == 0) return;
    final sameBooks =
        old.books.length == count &&
        Iterable<int>.generate(count).every((i) => old.books[i].id == widget.books[i].id);
    final index = _indexOf(widget.focusId);
    if (!sameBooks) {
      // Stay with the same book if it is still here.
      final target = index >= 0 ? index : _centre.clamp(0, count - 1);
      final distance = (target - _offset.value).abs();
      _centre = target;
      if (distance > 6 || widget.books.length < old.books.length) {
        _offset.stop();
        _offset.value = target.toDouble();
      } else {
        scrollTo(target);
      }
      if (widget.books[target].id != widget.focusId) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onFocus(widget.books[target].id);
        });
      }
    } else if (index >= 0 && index != _centre && _dragFrom == null) {
      scrollTo(index);
    }
  }

  @override
  void dispose() {
    _offset.dispose();
    _lean.dispose();
    _entrance.dispose();
    _faces.dispose();
    super.dispose();
  }

  void _onOffset() {
    final now = _clock.elapsedMicroseconds;
    final elapsed = (now - _lastTime) / 1e6;
    final value = _offset.value;
    if (elapsed > 0.002) {
      final speed = elapsed > 0.1 ? 0.0 : (value - _last) / elapsed;
      _speed += (speed - _speed) * 0.35;
      _last = value;
      _lastTime = now;
      // Books lag behind the shelf and settle as it slows.
      final lean = (-_speed * 0.0105).clamp(-0.13, 0.13);
      _lean.animateWith(SpringSimulation(Springs.bouncy, _lean.value, lean, _lean.velocity));
    }
    widget.shift.value = value;
    final count = widget.books.length;
    if (count == 0) return;
    final nearest = value.round().clamp(0, count - 1);
    if (nearest != _centre) {
      _centre = nearest;
      Native.instance.haptic();
      widget.onFocus(widget.books[nearest].id);
    }
  }

  void _rest() {
    _speed = 0;
    _lean.spring(0, Springs.bouncy);
  }

  void scrollTo(int index) => _offset.spring(index.toDouble(), Springs.shelf).whenComplete(_rest);

  // -------------------------------------------------------------- gestures

  void _onDragStart(DragStartDetails details) {
    _offset.stop();
    _dragFrom = _offset.value;
    _dragged = 0;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _dragged += details.delta.dx;
    final last = widget.books.length - 1;
    double give(double over) => 0.55 * (1 - exp(-over / 0.55));
    var next = _dragFrom! - _dragged / _geometry!.unit;
    if (next < 0) {
      next = -give(-next);
    } else if (next > last) {
      next = last + give(next - last);
    }
    _offset.value = next;
  }

  void _onDragEnd(DragEndDetails details) {
    _dragFrom = null;
    final last = widget.books.length - 1;
    final from = _offset.value;
    final speed = (-(details.primaryVelocity ?? 0) / _geometry!.unit).clamp(-40.0, 40.0);
    final target = (from + speed * 0.42).round().clamp(0, last);
    if ((target - from).abs() < 1.6 || from < 0 || from > last) {
      _offset.spring(target.toDouble(), Springs.shelf, velocity: speed).whenComplete(_rest);
    } else {
      _offset.animateWith(_Glide(from, target.toDouble())).whenComplete(_rest);
    }
  }

  /// The book under a point, looking at the nearest ones first.
  int _bookAt(Offset point) {
    final geometry = _geometry!;
    final poses = geometry.poses(_offset.value);
    final order = poses.keys.toList()
      ..sort((a, b) => (a - _offset.value).abs().compareTo((b - _offset.value).abs()));
    for (final i in order) {
      final size = geometry.sizes[i];
      final m = geometry.place(poses[i]!, size).storage;
      Offset project(double x, double y, double z) {
        final w = m[3] * x + m[7] * y + m[11] * z + m[15];
        return Offset(
          (m[0] * x + m[4] * y + m[8] * z + m[12]) / w,
          (m[1] * x + m[5] * y + m[9] * z + m[13]) / w,
        );
      }

      final w = size.width / 2;
      final h = size.height / 2;
      final t = size.thickness / 2;
      final outline = Path()
        ..addPolygon([
          project(-w, -h, -t),
          project(-w, -h, t),
          project(w, -h, t),
          project(w, h, t),
          project(-w, h, t),
          project(-w, h, -t),
        ], true);
      if (outline.contains(point) ||
          (outline.getBounds().inflate(4).contains(point) && size.thickness < 44)) {
        return i;
      }
    }
    return -1;
  }

  void _onTapUp(TapUpDetails details) {
    final index = _bookAt(details.localPosition);
    if (index < 0) return;
    if (index == _offset.value.round() && (_offset.value - index).abs() < 0.2) {
      widget.onOpen(widget.books[index]);
    } else {
      scrollTo(index);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final screen = box.biggest;
      return ValueListenableBuilder(
        valueListenable: Native.instance.insets,
        builder: (context, insets, _) {
          final key = Object.hash(
            screen,
            insets,
            Object.hashAll(
              widget.books.map((book) => Object.hash(book.id, book.coverAspect, book.size)),
            ),
          );
          if (_geometryKey != key) {
            _geometryKey = key;
            _geometry = ShelfGeometry(screen, insets, widget.books);
            final floor = _geometry!.floor / screen.height;
            WidgetsBinding.instance.addPostFrameCallback((_) => widget.onFloor?.call(floor));
          }
          return Semantics(
            label: _centre < widget.books.length ? widget.books[_centre].title : null,
            onTap: () => widget.onOpen(widget.books[_centre]),
            onIncrease: () => scrollTo(min(_centre + 1, widget.books.length - 1)),
            onDecrease: () => scrollTo(max(_centre - 1, 0)),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: widget.enabled ? _onDragStart : null,
              onHorizontalDragUpdate: widget.enabled ? _onDragUpdate : null,
              onHorizontalDragEnd: widget.enabled ? _onDragEnd : null,
              onTapUp: widget.enabled ? _onTapUp : null,
              onLongPressStart: !widget.enabled
                  ? null
                  : (details) {
                      final index = _bookAt(details.localPosition);
                      if (index < 0) return;
                      Native.instance.haptic('long');
                      if (index != _centre) scrollTo(index);
                      widget.onMore(widget.books[index]);
                    },
              child: RepaintBoundary(
                child: CustomPaint(
                  size: Size.infinite,
                  painter: ShelfPainter(
                    geometry: _geometry!,
                    books: widget.books,
                    numbers: widget.numbers,
                    faces: _faces,
                    scene: widget.scene,
                    tinted: widget.tinted,
                    pixels: MediaQuery.devicePixelRatioOf(context),
                    offset: _offset,
                    lean: _lean,
                    opening: widget.opening,
                    openingId: widget.openingId,
                    entrance: _entrance,
                    page: widget.page,
                    covers: CoverImages.instance,
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

/// Slows down evenly and comes to rest exactly on a book.
class _Glide extends Simulation {
  _Glide(this.from, this.to);

  final double from;
  final double to;
  static const _time = 0.30;

  @override
  double x(double t) => isDone(t) ? to : to - (to - from) * exp(-t / _time);

  @override
  double dx(double t) => isDone(t) ? 0 : (to - from) / _time * exp(-t / _time);

  @override
  bool isDone(double t) => (to - from).abs() * exp(-t / _time) < 0.0015;
}
