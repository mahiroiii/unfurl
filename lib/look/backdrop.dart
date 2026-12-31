import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'scene.dart';

/// The compiled shaders of the scenes, loaded once.
abstract final class Shaders {
  static final _programs = <String, ui.FragmentProgram>{};

  /// Tests turn this off: without a graphics card shaders are very slow.
  @visibleForTesting
  static bool enabled = true;

  static Future<void> load(String name) async {
    if (_programs.containsKey(name) || !enabled) return;
    try {
      _programs[name] = await ui.FragmentProgram.fromAsset('shaders/$name.frag');
    } on Exception catch (error) {
      // The scene falls back to its plain gradient.
      debugPrint('Shader $name: $error');
    }
  }

  static ui.FragmentShader? create(String name) =>
      enabled ? _programs[name]?.fragmentShader() : null;
}

/// A scene behind the shelf. The soft part (sky, light, hills) is a shader
/// drawn small and scaled up, which costs little; what is sharp (stars, rain,
/// petals) is drawn over it at full size. [shift] slides the view as the shelf
/// scrolls, and [floor] is where the shelf stands, as a fraction of the height.
class Backdrop extends StatefulWidget {
  const Backdrop({
    super.key,
    required this.scene,
    this.shift,
    this.moving = true,
    this.floor = 0.6,
    this.scale = 1,
  });

  final Scene scene;
  final ValueListenable<double>? shift;
  final bool moving;
  final double floor;

  /// Shrinks what falls and glows, for previews.
  final double scale;

  @override
  State<Backdrop> createState() => _BackdropState();
}

class _BackdropState extends State<Backdrop> with SingleTickerProviderStateMixin {
  // Every backdrop shares one clock, so a preview matches the real thing.
  static final Stopwatch _clock = Stopwatch()..start();

  final _time = ValueNotifier<double>(_clock.elapsedMicroseconds / 1e6 + 40);
  late final Ticker _ticker = createTicker(
    (_) => _time.value = _clock.elapsedMicroseconds / 1e6 + 40,
  );
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _prepare();
    if (widget.moving) _ticker.start();
  }

  Future<void> _prepare() async {
    final name = widget.scene.shader;
    _shader = Shaders.create(name);
    if (_shader != null) return;
    await Shaders.load(name);
    if (mounted && widget.scene.shader == name) setState(() => _shader = Shaders.create(name));
  }

  @override
  void didUpdateWidget(Backdrop old) {
    super.didUpdateWidget(old);
    if (old.scene.shader != widget.scene.shader) _prepare();
    if (widget.moving != _ticker.isActive) {
      widget.moving ? _ticker.start() : _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _BackdropPainter(
        scene: widget.scene,
        shader: _shader,
        time: _time,
        shift: widget.shift,
        floor: widget.floor,
        scale: widget.scale,
      ),
    ),
  );
}

// How finely each shader is drawn, in samples per logical pixel.
const _detail = {
  'clouds': 0.6,
  'paper': 0.9,
  'hills': 1.6,
  'stars': 0.6,
  'aurora': 0.9,
  'glow': 0.6,
};

class _BackdropPainter extends CustomPainter {
  _BackdropPainter({
    required this.scene,
    required this.shader,
    required this.time,
    required this.shift,
    required this.floor,
    required this.scale,
  }) : super(repaint: Listenable.merge([time, shift]));

  final Scene scene;
  final ui.FragmentShader? shader;
  final ValueListenable<double> time;
  final ValueListenable<double>? shift;
  final double floor;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final area = Offset.zero & size;
    canvas.clipRect(area);
    final t = time.value;
    final x = shift?.value ?? 0;
    final shader = this.shader;
    if (shader == null) {
      canvas.drawRect(
        area,
        Paint()
          ..shader = ui.Gradient.linear(area.topCenter, area.bottomCenter, [
            scene.top,
            scene.bottom,
          ]),
      );
    } else {
      final detail = _detail[scene.shader] ?? 1;
      final small = Size(
        (size.width * detail).ceilToDouble(),
        (size.height * detail).ceilToDouble(),
      );
      final uniforms = [
        small.width, small.height, t, x, //
        scene.top.r, scene.top.g, scene.top.b,
        scene.bottom.r, scene.bottom.g, scene.bottom.b,
        scene.glow.r, scene.glow.g, scene.glow.b,
      ];
      for (var i = 0; i < uniforms.length; i++) {
        shader.setFloat(i, uniforms[i]);
      }
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawRect(Offset.zero & small, Paint()..shader = shader);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(small.width.toInt(), small.height.toInt());
      picture.dispose();
      canvas.drawImageRect(
        image,
        Offset.zero & small,
        area,
        Paint()..filterQuality = FilterQuality.low,
      );
      image.dispose();
    }
    switch (scene.weather) {
      case Weather.none:
        break;
      case Weather.stars:
        _paintStars(canvas, size, t, x, many: scene.shader == 'stars');
      case Weather.rain:
        _paintRain(canvas, size, t);
      case Weather.petals:
        _paintPetals(canvas, size, t, x);
      case Weather.fireflies:
        _paintFireflies(canvas, size, t, x);
    }
  }

  // ----------------------------------------------------------------- stars

  void _paintStars(Canvas canvas, Size size, double t, double shift, {required bool many}) {
    final random = Random(11);
    final paint = Paint();
    final count = many ? 170 : 80;
    for (var i = 0; i < count; i++) {
      final depth = random.nextDouble();
      final x = (random.nextDouble() * 1.1 - shift * 0.006 * (0.4 + depth)) % 1.1 - 0.05;
      final y = pow(random.nextDouble(), many ? 1.1 : 1.6) * (many ? 0.96 : 0.62);
      final phase = random.nextDouble() * 6.3;
      final speed = 0.5 + random.nextDouble() * 1.9;
      final twinkle = 0.62 + 0.38 * sin(t * speed + phase);
      final radius = (0.35 + 1.0 * depth * depth * depth) * scale;
      final tint = random.nextDouble();
      final color = Color.lerp(const Color(0xFFFFF3E2), const Color(0xFFCAD8FF), tint)!;
      final at = Offset(x * size.width, y * size.height);
      paint.color = color.withValues(alpha: (0.30 + 0.70 * depth) * twinkle);
      canvas.drawCircle(at, radius, paint);
      if (depth > 0.93) {
        // The brightest ones flare.
        final reach = radius * (4.5 + 2.5 * twinkle);
        paint
          ..color = color.withValues(alpha: 0.34 * twinkle)
          ..strokeWidth = 0.6 * scale;
        canvas.drawLine(at - Offset(reach, 0), at + Offset(reach, 0), paint);
        canvas.drawLine(at - Offset(0, reach), at + Offset(0, reach), paint);
      }
    }
    // A shooting star now and then, each on a path of its own.
    const every = 9.0;
    final turn = (t / every).floor();
    final phase = (t / every - turn) * every / 1.1;
    if (phase < 1) {
      final path = Random(turn * 7919);
      final from = Offset(
        size.width * (0.25 + 0.75 * path.nextDouble()),
        size.height * (0.03 + 0.22 * path.nextDouble()),
      );
      final way = Offset(-size.width * (0.45 + 0.25 * path.nextDouble()), size.width * 0.30);
      final head = from + way * Curves.easeIn.transform(phase);
      final tail = from + way * Curves.easeIn.transform(max(0, phase - 0.32));
      if ((head - tail).distance > 0.5) {
        final light = sin(phase * pi);
        canvas.drawLine(
          tail,
          head,
          Paint()
            ..strokeWidth = 1.7 * scale
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(tail, head, [
              const Color(0x00FFFFFF),
              Color.fromRGBO(255, 255, 255, 0.92 * light),
            ]),
        );
      }
    }
  }

  // ------------------------------------------------------------------ rain

  void _paintRain(Canvas canvas, Size size, double t) {
    final random = Random(5);
    final paint = Paint()..strokeCap = StrokeCap.round;
    const slant = 0.085;
    // Three depths: nearer drops are longer, faster and brighter.
    for (var layer = 0; layer < 3; layer++) {
      final near = layer / 2;
      final length = (13 + 20 * near) * scale;
      final speed = (560 + 620 * near) * scale;
      final points = <Offset>[];
      for (var i = 0; i < 34; i++) {
        final span = size.height + 160;
        final y =
            (random.nextDouble() * span + t * speed * (0.88 + 0.24 * random.nextDouble())) % span -
            80;
        final x = random.nextDouble() * (size.width + 80) - 40 - (y - size.height / 2) * slant;
        points
          ..add(Offset(x, y))
          ..add(Offset(x + length * slant, y - length));
      }
      paint
        ..strokeWidth = (0.7 + 0.6 * near) * scale
        ..color = Color.fromRGBO(205, 224, 236, 0.10 + 0.13 * near);
      canvas.drawPoints(ui.PointMode.lines, points, paint);
    }
    // Rings where drops meet the wet floor.
    final ring = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 16; i++) {
      final every = 1.3 + random.nextDouble() * 1.5;
      final offset = random.nextDouble() * every;
      final turn = ((t + offset) / every).floor();
      final age = ((t + offset) / every - turn);
      final spot = Random(turn * 131 + i);
      final depth = spot.nextDouble();
      final center = Offset(
        spot.nextDouble() * size.width,
        size.height * (floor + 0.012 + 0.16 * depth * depth),
      );
      final radius = (5 + 26 * (0.35 + 0.65 * depth)) * age * scale;
      ring
        ..strokeWidth = (1.3 - 0.8 * age) * scale
        ..color = Color.fromRGBO(200, 222, 236, 0.30 * (1 - age) * (0.4 + 0.6 * depth));
      canvas.drawOval(
        Rect.fromCenter(center: center, width: radius * 2, height: radius * 0.52),
        ring,
      );
    }
  }

  // ---------------------------------------------------------------- petals

  static final Path _petal = Path()
    ..moveTo(0, 1)
    ..cubicTo(-0.85, 0.45, -0.72, -0.62, -0.20, -0.98)
    ..lineTo(0, -0.78)
    ..lineTo(0.20, -0.98)
    ..cubicTo(0.72, -0.62, 0.85, 0.45, 0, 1)
    ..close();

  void _paintPetals(Canvas canvas, Size size, double t, double shift) {
    final random = Random(23);
    final paint = Paint();
    for (var i = 0; i < 30; i++) {
      final near = random.nextDouble();
      final speed = (20 + 34 * near) * scale;
      final span = size.height + 80;
      final y = (random.nextDouble() * span + t * speed) % span - 40;
      final sway = random.nextDouble() * 6.3;
      final width = size.width + 100;
      final x =
          (random.nextDouble() * width +
                  t * (7 + 11 * near) * scale +
                  26 * scale * sin(t * 0.7 + sway) -
                  shift * (4 + 14 * near)) %
              width -
          50;
      final spin = t * (0.7 + 1.1 * random.nextDouble()) + sway;
      final radius = (3.6 + 6.4 * near) * scale;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(sway + 0.7 * sin(t * 0.5 + sway));
      // Turning over in the air: the petal narrows and shows its paler back.
      final face = cos(spin);
      canvas.scale(radius * (0.25 + 0.75 * face.abs()), radius);
      paint.color = Color.lerp(
        const Color(0xFFF49DB4),
        const Color(0xFFFFDCE4),
        face > 0 ? 0.25 + 0.5 * face : 0.9,
      )!.withValues(alpha: 0.50 + 0.42 * near);
      canvas.drawPath(_petal, paint);
      canvas.restore();
    }
  }

  // ------------------------------------------------------------- fireflies

  void _paintFireflies(Canvas canvas, Size size, double t, double shift) {
    final random = Random(3);
    for (var i = 0; i < 30; i++) {
      final near = random.nextDouble();
      final a = random.nextDouble() * 6.3;
      final b = random.nextDouble() * 6.3;
      final home = Offset(random.nextDouble(), 0.10 + 0.80 * random.nextDouble());
      final speed = 0.10 + 0.14 * random.nextDouble();
      final at = Offset(
        (home.dx +
                0.11 * sin(t * speed + a) +
                0.05 * sin(t * speed * 2.3 + b) -
                shift * 0.004 * near) %
            1.0 *
            size.width,
        (home.dy + 0.06 * cos(t * speed * 1.3 + b) + 0.03 * sin(t * speed * 2.9 + a)) * size.height,
      );
      // Each one lights up slowly, holds, and goes dark for a while.
      final beat = sin(t * (0.55 + 0.6 * random.nextDouble()) + a);
      final light = Curves.easeInOut.transform(((beat + 0.35) / 1.1).clamp(0.0, 1.0));
      if (light <= 0.01) continue;
      final radius = (9 + 17 * near) * scale;
      canvas.drawCircle(
        at,
        radius,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(
            at,
            radius,
            [
              Color.fromRGBO(236, 255, 138, 0.62 * light),
              Color.fromRGBO(170, 226, 84, 0.18 * light),
              const Color(0x00A0D850),
            ],
            const [0, 0.32, 1],
          ),
      );
      canvas.drawCircle(
        at,
        (0.9 + 1.1 * near) * scale,
        Paint()..color = Color.fromRGBO(252, 255, 214, 0.95 * light),
      );
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      old.scene != scene || old.shader != shader || old.floor != floor || old.scale != scale;
}
