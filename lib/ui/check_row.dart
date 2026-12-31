import 'package:flutter/widgets.dart';

import '../look/icon.dart';
import '../look/palette.dart';

/// A line in a list of things to pick from.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.text,
    required this.on,
    required this.onChanged,
    this.trailing,
  });

  final String text;
  final bool on;
  final ValueChanged<bool> onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      container: true,
      checked: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!on),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: on ? palette.accent : palette.accent.withValues(alpha: 0),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: on ? palette.accent : palette.text3, width: 1.6),
                ),
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  scale: on ? 1 : 0,
                  child: LineIcon(Glyph.check, size: 13, weight: 3.2, color: palette.onAccent),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, color: on ? palette.text : palette.text3),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
