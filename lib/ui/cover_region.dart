import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../native.dart';

/// Parts of the interface that lie over the page while the page itself takes
/// touches. Android asks here, through [_send], what not to pass on.
abstract final class _Covered {
  static final _areas = <Object, Rect>{};
  static List<Rect> _sent = const [];
  static bool _pending = false;

  static void set(Object owner, Rect? area) {
    if (_areas[owner] == area) return;
    area == null ? _areas.remove(owner) : _areas[owner] = area;
    if (_pending) return;
    _pending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _send());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  static void _send() {
    _pending = false;
    final next = _areas.values.toList();
    if (next.length == _sent.length &&
        Iterable<int>.generate(next.length).every((i) => next[i] == _sent[i])) {
      return;
    }
    _sent = next;
    Native.instance.engineView(covered: next);
  }
}

/// Keeps the touches on its child, even while the page takes all others.
class CoverRegion extends SingleChildRenderObjectWidget {
  const CoverRegion({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCoverRegion(View.of(context).devicePixelRatio);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderCoverRegion).pixels = View.of(context).devicePixelRatio;
}

class _RenderCoverRegion extends RenderProxyBox {
  _RenderCoverRegion(this.pixels);

  double pixels;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final area = MatrixUtils.transformRect(getTransformTo(null), Offset.zero & size);
    _Covered.set(
      this,
      Rect.fromLTRB(
        area.left * pixels,
        area.top * pixels,
        area.right * pixels,
        area.bottom * pixels,
      ),
    );
  }

  @override
  void detach() {
    _Covered.set(this, null);
    super.detach();
  }
}
