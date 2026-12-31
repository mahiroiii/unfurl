import 'dart:math';

// Screen brightness on the scale of Android's own brightness slider.
//
// The slider position is perceptual: Android maps it to light through the
// hybrid log-gamma curve of BrightnessUtils, so half way is about a twelfth
// of full light. A window's brightness override is linear light instead, so a
// level from our slider is converted before it is applied, and the system's
// linear brightness is converted back to place our slider.

const _r = 0.5;
const _a = 0.17883277;
const _b = 0.28466892;
const _c = 0.55991073;

/// Slider level (0 to 1) to linear light (0 to 1).
double levelToLight(double level) {
  final value = level.clamp(0.0, 1.0);
  final light = value <= _r ? pow(value / _r, 2) : exp((value - _c) / _a) + _b;
  return (light / 12).clamp(0.0, 1.0).toDouble();
}

/// Linear light (0 to 1) to slider level (0 to 1).
double lightToLevel(double light) {
  final value = light.clamp(0.0, 1.0) * 12;
  return (value <= 1 ? sqrt(value) * _r : _a * log(value - _b) + _c).clamp(0.0, 1.0);
}
