import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unfurl/data/book.dart';
import 'package:unfurl/shelf/geometry.dart';

Book _book(int i) =>
    Book({'id': '$i', 'name': '$i.txt', 'format': 'TXT', 'size': 400000 + i * 90000});

void main() {
  const screen = Size(411, 914);
  final books = [for (var i = 0; i < 24; i++) _book(i)];
  final geometry = ShelfGeometry(screen, const EdgeInsets.only(top: 52, bottom: 48), books);

  Offset project(Matrix4 matrix, double x, double y, double z) {
    final m = matrix.storage;
    final w = m[3] * x + m[7] * y + m[11] * z + m[15];
    return Offset(
      (m[0] * x + m[4] * y + m[8] * z + m[12]) / w,
      (m[1] * x + m[5] * y + m[9] * z + m[13]) / w,
    );
  }

  test('books move without jumps as the shelf scrolls', () {
    var before = geometry.poses(0);
    for (var offset = 0.0; offset <= 23; offset += 0.02) {
      final now = geometry.poses(offset);
      for (final MapEntry(:key, value: pose) in now.entries) {
        final old = before[key];
        if (old == null) continue;
        expect((pose.x - old.x).abs(), lessThan(9), reason: 'book $key at $offset');
        expect((pose.turn - old.turn).abs(), lessThan(0.1));
      }
      before = now;
    }
  });

  test('every book stands on the same floor line', () {
    for (final offset in [0.0, 3.4, 11.0, 22.7]) {
      geometry.poses(offset).forEach((i, pose) {
        final size = geometry.sizes[i];
        final matrix = geometry.place(pose, size);
        final corners = [
          for (final x in [-0.5, 0.5])
            for (final z in [-0.5, 0.5])
              project(matrix, x * size.width, size.height / 2, z * size.thickness).dy,
        ];
        expect(corners.reduce(max), closeTo(geometry.floor, 0.6), reason: 'book $i at $offset');
      });
    }
  });

  test('books cover what is behind them wherever the shelf is', () {
    // Looks along rays from the viewer: of the books a ray meets, the nearest
    // has to be the one painted last.
    double? hit(Pose pose, BookSize size, double dx, double dz) {
      // The ray in the book's own axes.
      (double, double) turned(double x, double z) => (
        x * cos(pose.turn) - z * sin(pose.turn),
        x * sin(pose.turn) + z * cos(pose.turn),
      );
      final (px, pz) = turned(geometry.centre - pose.x, perspective - pose.z);
      final (qx, qz) = turned(dx, dz);
      var near = 0.0;
      var far = double.infinity;
      for (final (p, q, reach) in [(px, qx, size.width / 2), (pz, qz, size.thickness / 2)]) {
        if (q.abs() < 1e-9) {
          if (p.abs() > reach) return null;
          continue;
        }
        final a = (-reach - p) / q;
        final b = (reach - p) / q;
        near = max(near, min(a, b));
        far = min(far, max(a, b));
      }
      return near < far ? near : null;
    }

    var overlaps = 0;
    final wrong = <String>[];
    for (var offset = 0.0; offset <= 23; offset += 0.05) {
      final poses = geometry.poses(offset);
      final order = geometry.paintOrder(poses);
      expect(order.toSet(), poses.keys.toSet());
      for (var x = -40.0; x < screen.width + 40; x += 3) {
        final hits = <(double, int)>[
          for (final i in order)
            if (hit(poses[i]!, geometry.sizes[i], x - geometry.centre, -perspective)
                case final distance?)
              (distance, i),
        ];
        if (hits.length < 2) continue;
        overlaps++;
        final nearest = hits.reduce((a, b) => a.$1 <= b.$1 ? a : b).$2;
        if (hits.last.$2 != nearest) {
          wrong.add('at ${offset.toStringAsFixed(2)}, x $x: ${hits.last.$2} over $nearest');
        }
      }
    }
    expect(overlaps, greaterThan(1000));
    expect(wrong, isEmpty, reason: '${wrong.length} of $overlaps');
  });

  test('the focused book is centred and inside the screen', () {
    final pose = geometry.poses(5)[5]!;
    expect(pose.x, closeTo(geometry.centre, 1));
    final size = geometry.sizes[5];
    final matrix = geometry.place(pose, size);
    for (final x in [-0.5, 0.5]) {
      final corner = project(matrix, x * size.width, -size.height / 2, size.thickness / 2);
      expect(corner.dx, inInclusiveRange(20, 391));
      expect(corner.dy, greaterThan(52 + 40));
    }
  });

  test('an open book covers the screen, and a picture of it lands exactly', () {
    for (final landscape in [false, true]) {
      final size = landscape ? const Size(914, 411) : screen;
      final geometry = ShelfGeometry(size, EdgeInsets.zero, books);
      final book = geometry.sizes[2];
      final pose = geometry.opening(book, geometry.poses(2)[2]!, 1);
      final matrix = geometry.place(pose, book);
      final z = book.thickness / 2 - 1.5;
      final topLeft = project(matrix, -(book.width - 3) / 2, -(book.height - 6) / 2, z);
      final bottomRight = project(matrix, (book.width - 3) / 2, (book.height - 6) / 2, z);
      expect(topLeft.dx, lessThanOrEqualTo(0));
      expect(topLeft.dy, lessThanOrEqualTo(0));
      expect(bottomRight.dx, greaterThanOrEqualTo(size.width));
      expect(bottomRight.dy, greaterThanOrEqualTo(size.height));
      final shot = geometry.screenOnPage(book);
      for (final corner in [Offset.zero, Offset(size.width, size.height)]) {
        final at = shot.offset + corner * shot.scale;
        final landed = project(matrix, at.dx, at.dy, z);
        expect((landed - corner).distance, lessThan(0.05));
      }
    }
  });

  test('one book and no books', () {
    expect(ShelfGeometry(screen, EdgeInsets.zero, const []).poses(0), isEmpty);
    final single = ShelfGeometry(screen, EdgeInsets.zero, [_book(1)]);
    expect(single.poses(0)[0]!.x, closeTo(single.centre, 0.01));
    expect(single.poses(0.4)[0]!.x, lessThan(single.centre));
  });
}
