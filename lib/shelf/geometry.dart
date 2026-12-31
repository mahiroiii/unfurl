import 'dart:math';

import 'package:flutter/widgets.dart';

import '../data/book.dart';

/// The shelf in space: a row of upright books bent onto a shallow arc, seen
/// from a little above. Lengths are logical pixels; z points at the viewer.

const perspective = 1300.0;

/// The pulled-out book stays turned this far from the viewer, in radians.
const _facing = 32 * pi / 180;

/// Books drawn on each side of the focused one.
const shelfRange = 9;
const _gap = 3.0;

// The row bends onto a circle whose centre lies straight ahead of the viewer,
// each book facing that centre. Centred exactly on the viewer every spine
// would face the camera and the curve would vanish, so it sits a little in
// front: the books toward the edges turn slightly inward.
const _arcRadius = perspective * 0.5;

const headerHeight = 84.0;
const panelHeight = 228.0;

/// On a wide screen the panel stands beside the shelf instead of under it.
bool isWide(Size screen) => screen.width > screen.height * 1.1;
double sidePanelWidth(Size screen) => min(340, screen.width * 0.42);
const panelMargin = 24.0;

double _smooth(double t) => t * t * (3 - 2 * t);
double _lerp(double a, double b, double t) => a + (b - a) * t;
double easeInOutCubic(double t) => t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2;

/// The three sizes of one book.
class BookSize {
  BookSize(Book book, double base)
    : height = base,
      width = base * (book.coverAspect ?? 0.69).clamp(0.6, 0.78),
      thickness = base * 0.125 * _thickness(book);

  final double width;
  final double height;
  final double thickness;

  /// Books grow thicker slowly with the size of their file.
  static double _thickness(Book book) {
    final kilobytes = max(1.0, book.size / 1024);
    return (0.62 + log(kilobytes) / ln10 * 0.14).clamp(0.78, 1.3);
  }
}

/// Where a book is and how it is lit.
class Pose {
  const Pose({
    required this.x,
    required this.y,
    required this.z,
    required this.turn,
    this.lean = 0,
    this.light = 0,
    this.fade = 1,
    this.shadow = 1,
  });

  final double x;
  final double y;
  final double z;

  /// Around its upright axis: 0 shows the cover, π/2 the spine.
  final double turn;

  /// Sideways, about its foot.
  final double lean;

  /// 0 when the cover faces the light, 1 when the spine does.
  final double light;
  final double fade;
  final double shadow;
}

class ShelfGeometry {
  ShelfGeometry(this.screen, EdgeInsets insets, List<Book> books) : wide = isWide(screen) {
    final top = insets.top + headerHeight;
    final bottom = wide
        ? screen.height - insets.bottom - 12
        : screen.height - insets.bottom - panelHeight;
    final left = insets.left;
    final right = screen.width - insets.right - (wide ? panelMargin + sidePanelWidth(screen) : 0);
    end = wide ? right : screen.width;
    final bandHeight = max(120.0, bottom - top);
    base = min(bandHeight * 0.80, (right - left) * 0.54 / 0.69).clamp(150.0, 560.0);
    pull = base * 0.24;
    floor = top + bandHeight / 2 + base / 2;
    centre = left + (right - left) / 2;
    eye = floor - base * 1.24;
    unit = (base * 0.125 + _gap) * 1.5;
    sizes = [for (final book in books) BookSize(book, base)];
  }

  final Size screen;
  final bool wide;

  /// Where the shelf ends: the edge of the screen, or the panel beside it.
  late final double end;
  late final double base;

  /// How far the focused book comes forward.
  late final double pull;

  /// The line the books stand on, where the arc comes nearest.
  late final double floor;
  late final double centre;

  /// The height lines vanish at.
  late final double eye;

  /// The drag that moves the shelf by one book.
  late final double unit;
  late final List<BookSize> sizes;

  double _slot(BookSize size) =>
      (size.width * cos(_facing) + size.thickness * sin(_facing)) *
          (perspective / (perspective - pull)) +
      base * 0.1125;

  /// The books in view and where they stand when the shelf is scrolled to
  /// [offset], counted in books. [lean] tips them against the movement.
  Map<int, Pose> poses(double offset, {double lean = 0}) {
    final count = sizes.length;
    if (count == 0) return const {};
    final nearest = offset.round().clamp(0, count - 1);
    // Each book takes a slot along the row, and slots widen as a book comes
    // into focus. Positions are measured from book `k`, and the camera sits
    // between `k` and `k + 1`, so motion stays continuous while slots change.
    final k = count > 1 ? offset.floor().clamp(0, count - 2) : 0;
    final first = max(0, min(k, nearest - shelfRange));
    final last = min(count - 1, max(k + 1, nearest + shelfRange));
    double focus(int i) => _smooth((1 - (i - offset).abs()).clamp(0.0, 1.0));
    double slot(int i) => _lerp(sizes[i].thickness + _gap, _slot(sizes[i]), focus(i));
    final along = <int, double>{k: 0};
    for (var i = k + 1; i <= last; i++) {
      along[i] = along[i - 1]! + slot(i - 1) / 2 + slot(i) / 2;
    }
    for (var i = k - 1; i >= first; i--) {
      along[i] = along[i + 1]! - slot(i + 1) / 2 - slot(i) / 2;
    }
    final camera = count > 1 ? (offset - k) * along[k + 1]! : offset * unit;
    return {
      for (var i = first; i <= last; i++) i: _stand(sizes[i], along[i]! - camera, focus(i), lean),
    };
  }

  Pose _stand(BookSize size, double along, double focus, double lean) {
    // Laid out straight first: `along` runs down the shelf, `depth` comes
    // toward the viewer and `facing` turns the cover toward them.
    final depth = _lerp(-size.width / 2, pull, focus);
    final facing = _lerp(pi / 2, _facing, focus);
    // Then bent onto the arc; each book turns with its place on it.
    final phi = along / _arcRadius;
    final radius = _arcRadius - depth;
    final z = _arcRadius - radius * cos(phi);
    final turn = facing - phi;
    return Pose(
      x: centre + radius * sin(phi),
      y: standing(size, z, turn),
      z: z,
      turn: turn,
      lean: lean * (1 - 0.55 * focus),
      light: ((turn + phi) / (pi / 2)).clamp(0.0, 1.0),
    );
  }

  /// The order to paint books in, so that each one covers what lies behind it.
  /// Toward the edges the arc comes nearer to the viewer, so there the outer
  /// book is in front of its neighbour.
  List<int> paintOrder(Map<int, Pose> poses) {
    final order = <int>[];
    for (final i in poses.keys.toList()..sort()) {
      final at = order.isEmpty ? -1 : order.indexOf(i - 1);
      if (at < 0 || !_inFront(poses[i - 1]!, sizes[i - 1], poses[i]!, sizes[i])) {
        order.add(i);
      } else {
        order.insert(at, i);
      }
    }
    return order;
  }

  /// Whether book [a] hides book [b] where they overlap. Seen from above both
  /// are rectangles, and some side of one of them separates the two: the one
  /// on the viewer's side of that line is in front.
  bool _inFront(Pose a, BookSize sizeA, Pose b, BookSize sizeB) {
    double beyond(Pose from, double nx, double nz, double reach, double x, double z) =>
        (x - from.x) * nx + (z - from.z) * nz - reach;
    var best = double.negativeInfinity;
    var front = false;
    void trySides(Pose own, BookSize ownSize, Pose other, BookSize otherSize, bool ownIsA) {
      final across = (cos(own.turn), -sin(own.turn));
      final through = (sin(own.turn), cos(own.turn));
      for (final ((nx, nz), reach) in [
        (across, ownSize.width / 2),
        ((-across.$1, -across.$2), ownSize.width / 2),
        (through, ownSize.thickness / 2),
        ((-through.$1, -through.$2), ownSize.thickness / 2),
      ]) {
        // How far the other book stays clear of this side.
        var clear = double.infinity;
        for (final (u, v) in const [(-1, -1), (-1, 1), (1, -1), (1, 1)]) {
          final x =
              other.x +
              cos(other.turn) * u * otherSize.width / 2 +
              sin(other.turn) * v * otherSize.thickness / 2;
          final z =
              other.z -
              sin(other.turn) * u * otherSize.width / 2 +
              cos(other.turn) * v * otherSize.thickness / 2;
          clear = min(clear, beyond(own, nx, nz, reach, x, z));
        }
        if (clear <= best) continue;
        best = clear;
        final viewerBeyond = beyond(own, nx, nz, reach, centre, perspective) > 0;
        front = viewerBeyond != ownIsA;
      }
    }

    trySides(a, sizeA, b, sizeB, true);
    trySides(b, sizeB, a, sizeA, false);
    return front;
  }

  /// Seen from above, nearer books would sink below the others: this lifts
  /// each one until its nearest bottom corner meets the same floor line.
  double standing(BookSize size, double z, double turn) {
    final nearest = z + size.width / 2 * sin(turn).abs() + size.thickness / 2 * cos(turn).abs();
    return floor - size.height / 2 - (floor - eye) * nearest / perspective;
  }

  /// The pose in which a book's cover exactly fills [cell] on the screen.
  Pose flat(Rect cell, BookSize size) {
    final scale = cell.height / size.height;
    return Pose(
      x: centre + (cell.center.dx - centre) / scale,
      y: eye + (cell.center.dy - eye) / scale,
      z: perspective * (1 - 1 / scale) - size.thickness / 2,
      turn: 0,
    );
  }

  /// Maps the space of a book, its middle at the origin, to the screen.
  Matrix4 place(Pose pose, BookSize size) => _seen(
    Matrix4.identity()
      ..translateByDouble(pose.x, pose.y, pose.z, 1)
      ..rotateY(pose.turn)
      ..translateByDouble(0, size.height / 2, 0, 1)
      ..rotateZ(pose.lean)
      ..translateByDouble(0, -size.height / 2, 0, 1),
  );

  Matrix4 _seen(Matrix4 model) {
    return Matrix4.translationValues(centre, eye, 0)
      ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / perspective))
      ..multiply(Matrix4.translationValues(-centre, -eye, 0))
      ..multiply(model);
  }

  // --------------------------------------------------------------- opening

  /// How near a book comes for its first page to cover the whole screen.
  double fillDepth(BookSize size) {
    final fill = max(screen.height / (size.height - 6), screen.width / (size.width - 3)) * 1.04;
    return perspective * (1 - 1 / fill);
  }

  /// A book on its way from [from] to filling the screen, at [q] from 0 to 1:
  /// it turns to face the reader, swings its cover open and comes closer.
  Pose opening(BookSize size, Pose from, double q) {
    final e1 = _smooth((q / 0.45).clamp(0.0, 1.0));
    final e2 = easeInOutCubic(((q - 0.3) / 0.7).clamp(0.0, 1.0));
    const middle = perspective * (1 - 1 / 1.3);
    final z = _lerp(from.z, middle, e1) + (fillDepth(size) - middle) * e2;
    final scale = perspective / (perspective - z);
    return Pose(
      x: _lerp(from.x, centre + (screen.width / 2 - centre) / scale, e1),
      y: _lerp(from.y, eye + (screen.height / 2 - eye) / scale, e1),
      z: z,
      turn: _lerp(from.turn, 0, e1),
      light: from.light * (1 - e1),
      shadow: 1 - e1,
    );
  }

  /// How far the cover has swung open, in radians.
  double hinge(double q) => -165 * pi / 180 * easeInOutCubic(((q - 0.3) / 0.7).clamp(0.0, 1.0));

  /// Where the screen falls on the first page once the book is fully open: a
  /// picture of the screen placed there lands exactly on it.
  ({Offset offset, double scale}) screenOnPage(BookSize size) {
    final z = fillDepth(size);
    final bookScale = perspective / (perspective - z);
    final x = (screen.width / 2 - centre) / bookScale;
    final y = eye + (screen.height / 2 - eye) / bookScale;
    // The page lies just inside the front cover.
    final scale = perspective / (perspective - (z + size.thickness / 2 - 1.5));
    return (offset: Offset(-centre / scale - x, -eye / scale - y + eye), scale: 1 / scale);
  }
}
