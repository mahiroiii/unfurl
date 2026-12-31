#version 460 core
#include <flutter/runtime_effect.glsl>

// Curtains of light: a few folded sheets, bright along their lower hem and
// fading upwards.
uniform vec2 uSize;
uniform float uTime;
uniform float uShift;
uniform vec3 uTop;
uniform vec3 uBottom;
uniform vec3 uGlow;

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec3 color = mix(uTop, uBottom, smoothstep(0.0, 1.0, uv.y));
  vec3 violet = vec3(0.46, 0.34, 0.92);
  vec3 blue = vec3(0.16, 0.52, 0.86);
  for (int i = 0; i < 4; i++) {
    float k = float(i);
    float t = uTime * (0.045 + 0.012 * k);
    float x = uv.x * (1.25 + 0.3 * k) + k * 1.9 + uShift * (0.012 + 0.008 * k);
    float fold = sin(x * 2.4 + t * 1.7 + 1.6 * noise(vec2(x * 1.1, t))) * 0.075 +
        (noise(vec2(x * 1.7 - t, k * 5.0)) - 0.5) * 0.17;
    float hem = 0.30 + 0.085 * k + fold;
    float above = hem - uv.y;
    float rays = 0.55 + 0.45 * noise(vec2(x * 26.0 + fold * 30.0, t * 2.4)) *
        (0.6 + 0.4 * noise(vec2(x * 7.0, t)));
    float body = smoothstep(-0.012, 0.022, above) * exp(-max(above, 0.0) * (6.4 - 0.7 * k));
    float bright = body * rays * (0.34 + 0.66 * noise(vec2(x * 0.9 + 2.0, t * 0.8 + k)));
    vec3 hue = mix(uGlow, mix(blue, violet, 0.35 + 0.3 * sin(k + t)), clamp(above * 4.6, 0.0, 1.0));
    color += hue * bright * 0.62;
  }
  color += uGlow * 0.035 * smoothstep(0.75, 0.2, uv.y);
  color += (hash(FlutterFragCoord().xy) - 0.5) * 0.012;
  fragColor = vec4(color, 1.0);
}
