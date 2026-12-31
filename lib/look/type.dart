import 'package:flutter/widgets.dart';

import 'strings.dart';

/// Picks Chinese glyphs in the form readers of the interface expect.
Locale get glyphLocale => switch (language) {
  Language.zhHant => const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  _ => const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
};

/// Text styles. Headings and book titles are set in the bundled serif,
/// everything else in the system's typeface.
abstract final class Type {
  static const serif = 'Unfurl Serif';

  static TextStyle get base => TextStyle(
    fontSize: 15,
    height: 1.4,
    leadingDistribution: TextLeadingDistribution.even,
    decoration: TextDecoration.none,
    fontWeight: FontWeight.w400,
    locale: glyphLocale,
  );

  static const title = TextStyle(
    fontFamily: serif,
    fontWeight: FontWeight.w600,
    height: 1.28,
    leadingDistribution: TextLeadingDistribution.even,
  );

  static const label = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: 0.4);
  static const small = TextStyle(fontSize: 12, height: 1.35);
  static const code = TextStyle(
    fontFamily: 'monospace',
    fontSize: 11.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.7,
    height: 1.2,
  );
  static const numbers = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
}
