import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../data/book.dart';
import '../look/scene.dart';
import '../look/type.dart';
import 'book_faces.dart';
import 'geometry.dart';

/// What the first page of an opening book shows.
class FirstPage {
  const FirstPage({required this.paper, required this.ink, this.picture});

  final Color paper;
  final Color ink;

  /// The screen as it was when the book was last closed. Without one, the
  /// page shows the title.
  final ui.Image? picture;
}

/// Paints the books on the shelf, and the one being opened over them.
class ShelfPainter extends CustomPainter {
  ShelfPainter({
    required this.geometry,
    required this.books,
    required this.numbers,
    required this.faces,
    required this.scene,
    required this.tinted,
    required this.pixels,
    required this.offset,
    required this.lean,
    required this.opening,
    required this.entrance,
    required this.page,
    this.openingId,
    this.openingFrom,
    required Listenable covers,
  }) : super(repaint: Listenable.merge([offset, lean, opening, entrance, covers]));

  final ShelfGeometry geometry;
  final List<Book> books;
  final Map<String, int> numbers;
  final BookFaces faces;
  final Scene scene;
  final bool tinted;
  final double pixels;

  /// The scroll position, in books.
  final Animation<double> offset;
  final Animation<double> lean;

  /// How far the book [openingId] is open.
  final Animation<double> opening;

  /// Books arriving on the shelf, from 0 to 1.
  final Animation<double> entrance;
  final String? openingId;

  /// Where the opening book comes from if not from the shelf.
  final Pose? openingFrom;
  final FirstPage page;

  @override
  void paint(Canvas canvas, Size size) {
    if (books.isEmpty) return;
    final at = offset.value;
    final q = openingId == null ? 0.0 : opening.value;
    final away = Curves.easeInOut.transform((q / 0.45).clamp(0.0, 1.0));
    final shelf = openingFrom == null;
    final poses = shelf ? geometry.poses(at, lean: lean.value) : const <int, Pose>{};
    final open = openingId == null ? -1 : books.indexWhere((book) => book.id == openingId);

    if (shelf && away < 1) {
      if (geometry.wide) canvas.saveLayer(Offset.zero & size, Paint());
      _paintFloor(canvas, 1 - away);
      final arrive = entrance.value;
      final stand = <int, Pose>{};
      for (final MapEntry(key: i, value: pose) in poses.entries) {
        if (i == open && q > 0) continue;
        var placed = pose;
        if (away > 0) {
          placed = _moved(
            placed,
            dx: (i < open ? -1 : 1) * away * geometry.screen.width * 0.42,
            fade: 1 - away,
          );
        }
        if (arrive < 1) {
          // They come down one after another, from the middle outwards.
          final wait = 0.055 * (i - at).abs();
          final t = ((arrive * (1 + 0.055 * 8) - wait) / 0.62).clamp(0.0, 1.0);
          final fall = Curves.easeOutBack.transform(t);
          placed = _moved(
            placed,
            dy: -geometry.base * 0.42 * (1 - fall),
            lean: 0.16 * (1 - fall) * (i.isEven ? 1 : -1),
            fade: (t * 2.4).clamp(0.0, 1.0),
          );
        }
        stand[i] = placed;
      }
      final order = geometry.paintOrder(poses)..removeWhere((i) => !stand.containsKey(i));
      if (scene.reflection > 0 && q == 0) _paintReflection(canvas, order, stand, at);
      for (final i in order) {
        _paintShadow(canvas, stand[i]!, geometry.sizes[i]);
      }
      for (final i in order) {
        _paintBook(canvas, books[i], stand[i]!, geometry.sizes[i], near: (i - at).abs() < 1.5);
      }
      if (geometry.wide) _fadeOut(canvas, size);
    }

    if (open >= 0 && q > 0) {
      final size = geometry.sizes[open];
      final pose = geometry.opening(size, openingFrom ?? poses[open]!, q);
      if (shelf && pose.shadow > 0.01) _paintShadow(canvas, pose, size);
      _paintOpening(canvas, books[open], pose, size, q);
    }
  }

  /// On a wide screen the row melts away before it reaches the panel.
  void _fadeOut(Canvas canvas, Size size) {
    const melt = 88.0;
    canvas
      ..drawRect(
        Offset.zero & size,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset(geometry.end - melt, 0),
            Offset(geometry.end, 0),
            const [Color(0xff000000), Color(0x00000000)],
          ),
      )
      ..restore();
  }

  Pose _moved(Pose pose, {double dx = 0, double dy = 0, double lean = 0, double fade = 1}) => Pose(
    x: pose.x + dx,
    y: pose.y + dy,
    z: pose.z,
    turn: pose.turn,
    lean: pose.lean + lean,
    light: pose.light,
    fade: pose.fade * fade,
    shadow: pose.shadow * fade,
  );

  // ----------------------------------------------------------------- floor

  void _paintFloor(Canvas canvas, double strength) {
    final width = min(geometry.screen.width * 1.5, 1100.0);
    final area = Rect.fromCenter(
      center: Offset(geometry.centre, geometry.floor),
      width: width,
      height: geometry.base * 0.42,
    );
    canvas.save();
    canvas.translate(area.center.dx, area.center.dy);
    canvas.scale(area.width / 2, area.height / 2);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, 1, [
          scene.floor.withValues(alpha: scene.floor.a * strength),
          scene.floor.withValues(alpha: 0),
        ]),
    );
    canvas.restore();
  }

  void _paintShadow(Canvas canvas, Pose pose, BookSize size) {
    final strength = pose.shadow * scene.floor.a * 1.35;
    if (strength < 0.01) return;
    final matrix = geometry.place(pose, size)
      ..multiply(Matrix4.translationValues(0, size.height / 2 + 1, 0)..rotateX(pi / 2));
    canvas.save();
    canvas.transform(matrix.storage);
    canvas.scale(size.width * 0.62, size.thickness * 1.7);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [
            scene.floor.withValues(alpha: min(1, strength)),
            scene.floor.withValues(alpha: min(1, strength) * 0.42),
            scene.floor.withValues(alpha: 0),
          ],
          const [0, 0.5, 1],
        ),
    );
    canvas.restore();
  }

  /// Books mirrored in the floor, fading as they go down.
  void _paintReflection(Canvas canvas, List<int> order, Map<int, Pose> poses, double at) {
    final reach = geometry.base * 0.36;
    final area = Rect.fromLTWH(0, geometry.floor - 3, geometry.screen.width, reach);
    canvas.save();
    canvas.clipRect(area);
    canvas.saveLayer(area, Paint());
    for (final i in order) {
      _paintBook(
        canvas,
        books[i],
        poses[i]!,
        geometry.sizes[i],
        near: (i - at).abs() < 1.5,
        mirrored: true,
      );
    }
    canvas.drawRect(
      area,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(area.topCenter, area.bottomCenter, [
          Color.fromRGBO(0, 0, 0, scene.reflection),
          const Color(0x00000000),
        ]),
    );
    canvas.restore();
    canvas.restore();
  }

  // ------------------------------------------------------------------ book

  /// Runs [paint] in the plane of a face, if it faces the viewer.
  void _face(
    Canvas canvas,
    Matrix4 book,
    Matrix4 local,
    Size face,
    void Function(Rect area) paint, {
    bool always = false,
  }) {
    final matrix = book.multiplied(local);
    final m = matrix.storage;
    Offset project(double x, double y) {
      final w = m[3] * x + m[7] * y + m[15];
      return Offset((m[0] * x + m[4] * y + m[12]) / w, (m[1] * x + m[5] * y + m[13]) / w);
    }

    final a = project(-face.width / 2, -face.height / 2);
    final b = project(face.width / 2, -face.height / 2);
    final c = project(-face.width / 2, face.height / 2);
    final cross = (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);
    if (!always && cross <= 0.01) return;
    canvas.save();
    canvas.transform(m);
    paint(Rect.fromCenter(center: Offset.zero, width: face.width, height: face.height));
    canvas.restore();
  }

  Paint _lit(double dark, double fade) {
    final light = scene.bookLight;
    final amount = 1 - dark;
    return Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Color.fromRGBO(0, 0, 0, fade)
      ..colorFilter = ColorFilter.mode(
        Color.from(
          alpha: 1,
          red: light.r * amount,
          green: light.g * amount,
          blue: light.b * amount,
        ),
        BlendMode.modulate,
      );
  }

  static Rect _whole(ui.Image image) =>
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble());

  void _paintBook(
    Canvas canvas,
    Book book,
    Pose pose,
    BookSize size, {
    required bool near,
    bool mirrored = false,
  }) {
    if (pose.fade <= 0.004) return;
    final matrix = geometry.place(pose, size);
    if (mirrored) {
      matrix
        ..multiply(Matrix4.translationValues(0, size.height, 0))
        ..multiply(Matrix4.diagonal3Values(1, -1, 1));
    }
    // Mirrored faces wind the other way round.
    void face(Matrix4 local, Size area, void Function(Rect) paint) {
      if (!mirrored) return _face(canvas, matrix, local, area, paint);
      final flipped = local.multiplied(Matrix4.diagonal3Values(1, -1, 1));
      _face(canvas, matrix, flipped, area, (rect) {
        canvas.scale(1, -1);
        paint(rect);
      });
    }

    final Size(:width, :height) = Size(size.width, size.height);
    final thick = size.thickness;
    final number = numbers[book.id] ?? 1;
    final edge = faces.leaves;
    if (!mirrored) {
      face(
        Matrix4.rotationX(pi / 2)..translateByDouble(0, 0, height / 2 - 3, 1),
        Size(width - 4, thick - 3),
        (area) {
          canvas.rotate(pi / 2);
          canvas.drawImageRect(
            edge,
            _whole(edge),
            Rect.fromCenter(center: Offset.zero, width: area.height, height: area.width),
            _lit(0.05, pose.fade),
          );
        },
      );
    }
    face(
      Matrix4.rotationY(pi / 2)..translateByDouble(0, 0, width / 2 - 2, 1),
      Size(thick - 4, height - 6),
      (area) => canvas.drawImageRect(edge, _whole(edge), area, _lit(0.10, pose.fade)),
    );
    // Books on the left turn past the viewer and show a little of their back.
    face(Matrix4.rotationY(pi)..translateByDouble(0, 0, thick / 2, 1), Size(width, height), (area) {
      final back = faces.back(book, number, size, pixels, tinted: tinted);
      canvas.drawImageRect(back, _whole(back), area, _lit(0.30, pose.fade));
    });
    final spine = faces.spine(book, number, size, pixels, tinted: tinted);
    face(
      Matrix4.rotationY(-pi / 2)..translateByDouble(0, 0, width / 2, 1),
      Size(thick, height),
      (area) => canvas.drawImageRect(
        spine,
        _whole(spine),
        area,
        _lit((1 - pose.light) * 0.42, pose.fade),
      ),
    );
    face(
      Matrix4.translationValues(0, 0, thick / 2),
      Size(width, height),
      (area) => _paintFront(canvas, area, book, number, size, pose.light, pose.fade, near: near),
    );
  }

  void _paintFront(
    Canvas canvas,
    Rect area,
    Book book,
    int number,
    BookSize size,
    double light,
    double fade, {
    required bool near,
  }) {
    final front = faces.front(book, number, size, pixels, near: near);
    final whole = _whole(front);
    // A picture with other proportions is cropped, as on a printed jacket.
    final ratio = area.width / area.height;
    final source = whole.width / whole.height > ratio
        ? Rect.fromCenter(center: whole.center, width: whole.height * ratio, height: whole.height)
        : Rect.fromCenter(center: whole.center, width: whole.width, height: whole.width / ratio);
    canvas.drawImageRect(front, source, area, _lit(light * 0.42, fade));
    // The crease of the hinge, and a sheen that slides as the book turns.
    canvas.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.linear(
          area.centerLeft,
          area.centerRight,
          [
            Color.fromRGBO(0, 0, 0, 0.27 * fade),
            Color.fromRGBO(255, 255, 255, 0.20 * fade),
            Color.fromRGBO(0, 0, 0, 0.09 * fade),
            const Color(0x00000000),
          ],
          const [0, 0.018, 0.04, 0.085],
        ),
    );
    final sweep = area.width * (1.5 - 2.1 * light);
    canvas.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(area.left + sweep - area.width * 0.5, area.top),
          Offset(area.left + sweep + area.width * 0.1, area.top + area.width * 0.25),
          [
            const Color(0x00FFFFFF),
            Color.fromRGBO(255, 255, 255, (scene.dark ? 0.09 : 0.15) * fade),
            const Color(0x00FFFFFF),
          ],
          const [0, 0.5, 1],
        ),
    );
  }

  // --------------------------------------------------------------- opening

  void _paintOpening(Canvas canvas, Book book, Pose pose, BookSize size, double q) {
    final matrix = geometry.place(pose, size);
    final Size(:width, :height) = Size(size.width, size.height);
    final thick = size.thickness;
    final number = numbers[book.id] ?? 1;
    final edge = faces.leaves;
    final hinge = geometry.hinge(q);
    if (hinge > -0.02) {
      _paintBook(canvas, book, pose, size, near: true);
      return;
    }

    // The back board shows a little around the block of pages.
    _face(
      canvas,
      matrix,
      Matrix4.translationValues(0, 0, -thick / 2),
      Size(width, height),
      (area) => canvas.drawRect(area, Paint()..color = const Color(0xFFD8D2C5)),
      always: true,
    );
    _face(
      canvas,
      matrix,
      Matrix4.rotationY(pi / 2)..translateByDouble(0, 0, width / 2 - 2, 1),
      Size(thick - 4, height - 6),
      (area) => canvas.drawImageRect(edge, _whole(edge), area, _lit(0.10, 1)),
    );
    _face(
      canvas,
      matrix,
      Matrix4.translationValues(0, 0, thick / 2 - 1.5),
      Size(width - 3, height - 6),
      (area) => _paintFirstPage(canvas, area, book, size, q),
    );

    void cover() {
      final swing = Matrix4.translationValues(-width / 2, 0, thick / 2)
        ..rotateY(hinge)
        ..translateByDouble(width / 2, 0, 0, 1);
      _face(
        canvas,
        matrix,
        swing,
        Size(width, height),
        (area) => _paintFront(canvas, area, book, number, size, 0, 1, near: true),
      );
      _face(canvas, matrix, swing..rotateY(pi), Size(width, height), (area) {
        canvas.drawRect(
          area,
          Paint()
            ..shader = ui.Gradient.linear(
              area.centerRight,
              area.centerLeft,
              const [Color(0xFFD9D1C1), Color(0xFFF5F0E6), Color(0xFFECE5D8)],
              const [0, 0.3, 1],
            ),
        );
      });
    }

    // A few leaves follow the cover over, bending as they go.
    const leaves = 5;
    final turned = <int, double>{
      for (var i = 0; i < leaves; i++)
        i: Curves.easeInOut.transform(((q - 0.40 - i * 0.050) / 0.40).clamp(0.0, 1.0)),
    };
    void leaf(int i) {
      final t = turned[i]!;
      if (t > 0.002) _paintLeaf(canvas, matrix, size, -163 * pi / 180 * t, sin(t * pi));
    }

    if (hinge < -pi / 2) cover();
    for (var i = 0; i < leaves; i++) {
      if (turned[i]! >= 0.55) leaf(i);
    }
    for (var i = leaves - 1; i >= 0; i--) {
      if (turned[i]! < 0.55) leaf(i);
    }
    if (hinge >= -pi / 2) cover();
  }

  void _paintLeaf(Canvas canvas, Matrix4 book, BookSize size, double angle, double bend) {
    const strips = 9;
    final m = book.storage;
    final positions = Float32List((strips + 1) * 4);
    final colors = Int32List((strips + 1) * 2);
    final height = size.height / 2 - 3;
    final step = (size.width - 4) / strips;
    var x = -size.width / 2;
    var z = size.thickness / 2 - 0.5;
    for (var i = 0; i <= strips; i++) {
      final along = i / strips;
      // Air holds the outer edge back.
      final here = angle * (1 - 0.0 * along) + bend * 0.95 * (along - 0.25);
      for (final (row, y) in [(0, -height), (1, height)]) {
        final w = m[3] * x + m[7] * y + m[11] * z + m[15];
        final index = i * 4 + row * 2;
        positions[index] = (m[0] * x + m[4] * y + m[8] * z + m[12]) / w;
        positions[index + 1] = (m[1] * x + m[5] * y + m[9] * z + m[13]) / w;
        final light = (0.80 + 0.20 * cos(here).abs() - 0.10 * (1 - along)).clamp(0.0, 1.0);
        colors[i * 2 + row] = Color.lerp(const Color(0xFF6F6654), page.paper, light)!.toARGB32();
      }
      x += step * cos(here);
      z -= step * sin(here);
    }
    canvas.drawVertices(
      ui.Vertices.raw(ui.VertexMode.triangleStrip, positions, colors: colors),
      BlendMode.dst,
      Paint(),
    );
  }

  void _paintFirstPage(Canvas canvas, Rect area, Book book, BookSize size, double q) {
    canvas.drawRect(area, Paint()..color = page.paper);
    if (page.picture case final picture?) {
      final shot = geometry.screenOnPage(size);
      canvas.save();
      canvas.clipRect(area);
      canvas.drawImageRect(
        picture,
        _whole(picture),
        shot.offset & (geometry.screen * shot.scale),
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
    } else {
      final w = area.width;
      final title = TextPainter(
        text: TextSpan(
          text: book.title,
          style: Type.title.copyWith(
            color: page.ink,
            fontSize: w * 0.074,
            letterSpacing: w * 0.003,
            height: 1.4,
            locale: glyphLocale,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 4,
        ellipsis: '…',
      )..layout(maxWidth: w * 0.56);
      title.paint(canvas, Offset(-title.width / 2, -title.height / 2));
      final rule = Paint()
        ..color = page.ink.withValues(alpha: 0.32)
        ..strokeWidth = w * 0.004;
      final top = -title.height / 2 - w * 0.06;
      canvas.drawLine(Offset(-w * 0.045, top), Offset(w * 0.045, top), rule);
      if (book.author.isNotEmpty) {
        final author = TextPainter(
          text: TextSpan(
            text: book.author,
            style: Type.base.copyWith(
              color: page.ink.withValues(alpha: 0.6),
              fontSize: w * 0.042,
              letterSpacing: w * 0.003,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: w * 0.56);
        author.paint(canvas, Offset(-author.width / 2, title.height / 2 + w * 0.05));
      }
    }
    // The gutter and the shadow of the cover.
    final near = 1 - Curves.easeOut.transform(((q - 0.55) / 0.45).clamp(0.0, 1.0));
    if (near > 0.01) {
      canvas.drawRect(
        area,
        Paint()
          ..shader = ui.Gradient.linear(
            area.centerLeft,
            area.centerRight,
            [
              Color.fromRGBO(40, 30, 12, 0.34 * near),
              Color.fromRGBO(40, 30, 12, 0.05 * near),
              const Color(0x00000000),
            ],
            const [0, 0.22, 1],
          ),
      );
    }
  }

  @override
  bool shouldRepaint(ShelfPainter old) => true;
}
