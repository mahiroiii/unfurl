import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Springs, from quick and tight to loose.
abstract final class Springs {
  static final snappy = SpringDescription.withDampingRatio(mass: 1, stiffness: 520, ratio: 0.86);
  static final sheet = SpringDescription.withDampingRatio(mass: 1, stiffness: 330, ratio: 0.92);
  static final bouncy = SpringDescription.withDampingRatio(mass: 1, stiffness: 420, ratio: 0.58);
  static final shelf = SpringDescription.withDampingRatio(mass: 1, stiffness: 210, ratio: 0.94);
}

extension SpringDrive on AnimationController {
  /// Moves to [target] on a spring, starting from the current speed.
  TickerFuture spring(double target, SpringDescription spring, {double? velocity}) => animateWith(
    SpringSimulation(spring, value, target, velocity ?? this.velocity, snapToEnd: true),
  );
}

/// Fades and slides its child in, [delay] after it first appears.
class Appear extends StatefulWidget {
  const Appear({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = const Offset(0, 16),
    this.duration = const Duration(milliseconds: 460),
  });

  final Widget child;
  final Duration delay;
  final Offset offset;
  final Duration duration;

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: widget.duration);
  late final _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _timer = Timer(widget.delay, _controller.forward);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _curve,
    child: AnimatedBuilder(
      animation: _curve,
      builder: (context, child) =>
          Transform.translate(offset: widget.offset * (1 - _curve.value), child: child),
      child: widget.child,
    ),
  );
}

/// Turns the page of a whole theme: a picture of how things looked stays on
/// top while the new look spreads out from a point.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child});

  final Widget child;

  static RevealState of(BuildContext context) => context.findAncestorStateOfType<RevealState>()!;

  @override
  State<Reveal> createState() => RevealState();
}

class RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 780),
  );
  ui.Image? _before;
  Offset _origin = Offset.zero;

  // Before the first frame there is nothing to take a picture of.
  bool _painted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _painted = true);
  }

  /// Runs [change], uncovering its effect from [origin] outwards.
  void from(Offset origin, VoidCallback change) {
    final boundary = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary != null && _painted) {
      _drop();
      _before = boundary.toImageSync(pixelRatio: min(2, View.of(context).devicePixelRatio));
      _origin = origin;
      _controller
        ..value = 0
        ..forward().whenComplete(() {
          if (mounted) setState(_drop);
        });
    }
    setState(change);
  }

  void _drop() {
    _before?.dispose();
    _before = null;
  }

  @override
  void dispose() {
    _drop();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(key: _boundary, child: widget.child),
      if (_before case final before?)
        IgnorePointer(child: CustomPaint(painter: _RevealPainter(before, _origin, _controller))),
    ],
  );
}

class _RevealPainter extends CustomPainter {
  _RevealPainter(this.before, this.origin, this.progress) : super(repaint: progress);

  final ui.Image before;
  final Offset origin;
  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final reach = [
      area.topLeft,
      area.topRight,
      area.bottomLeft,
      area.bottomRight,
    ].map((corner) => (corner - origin).distance).reduce(max);
    final t = const Cubic(0.45, 0.02, 0.18, 1).transform(progress.value);
    final soft = 70.0;
    final radius = (reach + soft) * t;
    canvas.saveLayer(area, Paint());
    canvas.drawImageRect(
      before,
      Offset.zero & Size(before.width.toDouble(), before.height.toDouble()),
      area,
      Paint()..filterQuality = FilterQuality.low,
    );
    // Cuts a soft-edged hole that grows.
    if (radius > 0.5) {
      canvas.drawRect(
        area,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = ui.Gradient.radial(
            origin,
            radius,
            const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
            [0, max(0, (radius - soft) / radius), 1],
          ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RevealPainter old) => old.before != before || old.origin != origin;
}
