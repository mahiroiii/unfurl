// Screen brightness on the scale of Android's own brightness slider.
//
// The slider position is perceptual: Android maps it to light through the
// hybrid log-gamma curve of BrightnessUtils, so half way is about a twelfth
// of full light. A window's brightness override is linear light instead, so
// a level from our slider is converted before it is applied, and the
// system's linear brightness is converted back to place our slider.

const R = 0.5;
const A = 0.17883277;
const B = 0.28466892;
const C = 0.55991073;

const clamp01 = (value) => Math.min(1, Math.max(0, value));

/** Slider level (0..1) → linear light (0..1). */
export function levelToLinear(level) {
  const value = clamp01(level);
  const light = value <= R ? (value / R) ** 2 : Math.exp((value - C) / A) + B;
  return clamp01(light / 12);
}

/** Linear light (0..1) → slider level (0..1). */
export function linearToLevel(linear) {
  const value = clamp01(linear) * 12;
  return clamp01(value <= 1 ? Math.sqrt(value) * R : A * Math.log(value - B) + C);
}
