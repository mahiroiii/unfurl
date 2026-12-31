import 'dart:async';

import 'package:flutter/widgets.dart';

import '../look/icon.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/type.dart';
import '../native.dart';
import 'controls.dart';
import 'cover_region.dart';

class ToastAction {
  const ToastAction(this.text, this.onTap);

  final String text;
  final VoidCallback onTap;
}

class _Toast {
  _Toast(this.id, this.text, this.icon, this.detail, this.actions);

  final Object id;
  final String text;
  final Glyph? icon;
  final String? detail;
  final List<ToastAction> actions;
  final key = GlobalKey<_ToastCardState>();
  Timer? timer;
}

/// Short messages near the bottom of the screen.
class Toasts extends ChangeNotifier {
  Toasts._();

  static final instance = Toasts._();
  final List<_Toast> _items = [];

  /// Moves the messages up, clear of something at the bottom of the screen.
  final lift = ValueNotifier<double>(0);

  bool get isEmpty => _items.isEmpty;

  /// Shows a message. One with the same [id] is replaced in place, and with no
  /// [duration] it stays until dismissed.
  void show(
    String text, {
    Object? id,
    Glyph? icon,
    String? detail,
    List<ToastAction> actions = const [],
    Duration? duration = const Duration(milliseconds: 2400),
  }) {
    final toast = _Toast(id ?? Object(), text, icon, detail, actions);
    final index = _items.indexWhere((item) => item.id == toast.id);
    if (index >= 0) {
      _items[index].timer?.cancel();
      _items[index] = toast;
    } else {
      _items.add(toast);
      while (_items.length > 2) {
        _items.removeAt(0).timer?.cancel();
      }
    }
    if (duration != null) toast.timer = Timer(duration, () => dismiss(toast.id));
    notifyListeners();
  }

  void dismiss(Object id) {
    final toast = _items.where((item) => item.id == id).firstOrNull;
    if (toast == null) return;
    toast.timer?.cancel();
    void remove() {
      _items.remove(toast);
      notifyListeners();
    }

    final card = toast.key.currentState;
    card == null ? remove() : card.leave().whenComplete(remove);
  }
}

class ToastLayer extends StatelessWidget {
  const ToastLayer({super.key, this.bottom = 96});

  final double bottom;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([Native.instance.insets, Toasts.instance.lift]),
    builder: (context, child) {
      final insets = Native.instance.insets.value;
      return AnimatedPadding(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: EdgeInsets.fromLTRB(
          insets.left + 20,
          0,
          insets.right + 20,
          insets.bottom + bottom + Toasts.instance.lift.value,
        ),
        child: child,
      );
    },
    child: Align(
      alignment: Alignment.bottomCenter,
      child: ListenableBuilder(
        listenable: Toasts.instance,
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final toast in Toasts.instance._items) _ToastCard(key: toast.key, toast: toast),
          ],
        ),
      ),
    ),
  );
}

class _ToastCard extends StatefulWidget {
  const _ToastCard({super.key, required this.toast});

  final _Toast toast;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard> with SingleTickerProviderStateMixin {
  late final _in = AnimationController.unbounded(vsync: this, value: 0)..spring(1, Springs.bouncy);

  Future<void> leave() => _in
      .animateTo(0, duration: const Duration(milliseconds: 180), curve: Curves.easeIn)
      .orCancel
      .catchError((_) {});

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final toast = widget.toast;
    final ink = palette.dark ? const Color(0xFF16181D) : const Color(0xFFF8F6F1);
    final fill = palette.dark ? const Color(0xF5EDEBE6) : const Color(0xF21D1C1A);
    final accent = palette.dark ? const Color(0xFFB9452B) : const Color(0xFFFF9C80);
    return AnimatedBuilder(
      animation: _in,
      builder: (context, child) => Opacity(
        opacity: _in.value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 26 * (1 - _in.value)),
          child: Transform.scale(scale: 0.92 + 0.08 * _in.value, child: child),
        ),
      ),
      child: Semantics(
        liveRegion: true,
        child: CoverRegion(
          child: Container(
            margin: const EdgeInsets.only(top: 8),
            constraints: const BoxConstraints(maxWidth: 440),
            padding: EdgeInsets.fromLTRB(18, 13, toast.actions.isEmpty ? 18 : 8, 13),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(color: Color(0x40000000), blurRadius: 26, offset: Offset(0, 10)),
              ],
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: ink, fontSize: 14, fontWeight: FontWeight.w500),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (toast.icon != null) ...[
                    LineIcon(toast.icon!, size: 17, color: accent),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(toast.text, maxLines: 3, overflow: TextOverflow.ellipsis),
                        if (toast.detail case final detail?)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              detail,
                              style: Type.small.copyWith(color: ink.withValues(alpha: 0.66)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (final action in toast.actions)
                    Pressable(
                      onTap: () {
                        Toasts.instance.dismiss(toast.id);
                        action.onTap();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                        child: Text(
                          action.text,
                          style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
