import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../look/palette.dart';

/// A single line of text to type into, without any decoration.
class LineInput extends StatefulWidget {
  const LineInput({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onSubmitted,
    this.style,
    this.action = TextInputAction.done,
    this.maxLength,
    this.focus = true,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextStyle? style;
  final TextInputAction action;
  final int? maxLength;
  final bool focus;

  @override
  State<LineInput> createState() => _LineInputState();
}

class _LineInputState extends State<LineInput>
    implements TextSelectionGestureDetectorBuilderDelegate {
  @override
  final editableTextKey = GlobalKey<EditableTextState>();
  final _node = FocusNode();
  late final _gestures = TextSelectionGestureDetectorBuilder(delegate: this);

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final style = DefaultTextStyle.of(context).style
        .merge(widget.style)
        .copyWith(color: palette.text);
    return Semantics(
      container: true,
      label: widget.hint,
      child: _gestures.buildGestureDetector(
        behavior: HitTestBehavior.translucent,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) => widget.controller.text.isEmpty
                  ? IgnorePointer(
                      child: Text(
                        widget.hint,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.copyWith(color: palette.text3, fontWeight: FontWeight.w400),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            RepaintBoundary(
              child: EditableText(
                key: editableTextKey,
                controller: widget.controller,
                focusNode: _node,
                autofocus: widget.focus,
                style: style,
                cursorColor: palette.accent,
                backgroundCursorColor: palette.text3,
                selectionColor: palette.accent.withValues(alpha: 0.28),
                cursorRadius: const Radius.circular(2),
                cursorOpacityAnimates: true,
                rendererIgnoresPointer: true,
                textInputAction: widget.action,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                inputFormatters: [
                  FilteringTextInputFormatter.singleLineFormatter,
                  if (widget.maxLength != null) LengthLimitingTextInputFormatter(widget.maxLength),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
