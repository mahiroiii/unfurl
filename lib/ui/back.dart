import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// What the system's back gesture closes. The newest entry goes first; with
/// none left, Android closes the app itself.
class _BackStack with WidgetsBindingObserver {
  _BackStack() {
    WidgetsBinding.instance.addObserver(this);
  }

  final _entries = <_BackHandlerState>[];
  bool _handles = false;

  void add(_BackHandlerState entry) {
    _entries.add(entry);
    _tell();
  }

  void remove(_BackHandlerState entry) {
    _entries.remove(entry);
    _tell();
  }

  void _tell() {
    if (_handles == _entries.isNotEmpty) return;
    _handles = _entries.isNotEmpty;
    SystemNavigator.setFrameworkHandlesBack(_handles);
  }

  @override
  Future<bool> didPopRoute() async {
    if (_entries.isEmpty) return false;
    _entries.last.widget.onBack();
    return true;
  }
}

final _stack = _BackStack();

/// Calls [onBack] for the back gesture while [active].
class BackHandler extends StatefulWidget {
  const BackHandler({super.key, this.active = true, required this.onBack, required this.child});

  final bool active;
  final VoidCallback onBack;
  final Widget child;

  @override
  State<BackHandler> createState() => _BackHandlerState();
}

class _BackHandlerState extends State<BackHandler> {
  @override
  void initState() {
    super.initState();
    if (widget.active) _stack.add(this);
  }

  @override
  void didUpdateWidget(BackHandler old) {
    super.didUpdateWidget(old);
    if (old.active == widget.active) return;
    widget.active ? _stack.add(this) : _stack.remove(this);
  }

  @override
  void dispose() {
    if (widget.active) _stack.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
