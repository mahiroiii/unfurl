#version 460 core
#include <flutter/runtime_effect.glsl>

// Ink-wash hills: each ridge is dark along its crest and dissolves into the
// mist below it. Nearer ridges are darker and slide further with the shelf.
uniform vec2 uSize;
uniform float uTime;
uniform float uShift;
uniform vec3 uTop;
uniform vec3 uBottom;
uniform vec3 uGlow;

out vec4 fragColor;

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

float line(float x) {
  float i = floor(x);
  float f = fract(x);
  f = f * f * (3.0 - 2.0 * f);
  return mix(hash(i), hash(i + 1.0), f);
}

float ridge(float x) {
  return 0.56 * line(x) + 0.26 * line(x * 2.3 + 4.1) + 0.12 * line(x * 5.1 + 1.7) +
      0.06 * line(x * 11.3 + 8.2);
}

float hash2(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash2(i), hash2(i + vec2(1.0, 0.0)), f.x),
             mix(hash2(i + vec2(0.0, 1.0)), hash2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float ratio = uSize.y / uSize.x;
  vec3 paper = mix(uTop, uBottom, smoothstep(0.1, 1.0, uv.y));
  vec3 color = paper;

  // A pale sun behind the farthest hills.
  float disc = length(vec2(uv.x - 0.76, (uv.y - 0.205) * ratio));
  color = mix(color, uGlow, (1.0 - smoothstep(0.070, 0.074, disc)) * 0.80);
  color += uGlow * exp(-9.0 * disc) * 0.10;

  vec3 ink = vec3(0.16, 0.24, 0.23);
  for (int i = 0; i < 5; i++) {
    float k = float(i);
    float depth = k / 4.0;
    float x = uv.x * mix(2.6, 1.7, depth) + k * 7.31 + uShift * mix(0.010, 0.055, depth);
    float crest = 0.235 + k * 0.088 - ridge(x) * mix(0.105, 0.165, depth);
    float below = uv.y - crest;
    float body = smoothstep(0.0, 0.0025, below);
    float drift = noise(vec2(uv.x * 2.2 - uTime * (0.012 + 0.008 * k) + k * 3.0, uv.y * 5.0 + k));
    float wash = exp(-below * mix(17.0, 9.5, depth)) * mix(0.75, 1.12, drift);
    float strength = mix(0.17, 0.52, depth * depth) * wash;
    color = mix(color, mix(paper, ink, 0.86), body * clamp(strength, 0.0, 0.82));
  }

  // Slow mist across the valleys.
  float mist = noise(vec2(uv.x * 1.6 - uTime * 0.02 + uShift * 0.02, uv.y * 6.0)) *
      smoothstep(0.26, 0.46, uv.y) * smoothstep(0.86, 0.52, uv.y);
  color = mix(color, mix(paper, vec3(1.0), 0.35), mist * 0.34);
  color += (hash2(FlutterFragCoord().xy) - 0.5) * 0.012;
  fragColor = vec4(color, 1.0);
}
