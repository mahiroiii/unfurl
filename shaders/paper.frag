#version 460 core
#include <flutter/runtime_effect.glsl>

// Sunlight through a window onto paper, broken by leaves that sway outside.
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

// One leaf-shaped shadow per cell, pointing its own way.
float leaves(vec2 p, float soft) {
  float shade = 0.0;
  vec2 cell = floor(p);
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      vec2 at = cell + vec2(float(x), float(y));
      float seed = hash(at);
      if (seed < 0.34) continue;
      vec2 q = p - at - vec2(0.5) - 0.42 * vec2(hash(at + 3.7) - 0.5, hash(at + 9.1) - 0.5);
      float turn = 0.9 + (seed - 0.5) * 2.4;
      q = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * q;
      float half_ = 0.52 + 0.22 * hash(at + 5.3);
      float along = clamp(q.x / half_, -1.0, 1.0);
      float wide = 0.17 * (1.0 - along * along) * (1.0 - 0.35 * along);
      float d = max(abs(q.y) - wide, abs(q.x) - half_);
      shade = max(shade, 1.0 - smoothstep(-soft, soft, d));
    }
  }
  return shade;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float ratio = uSize.y / uSize.x;
  vec2 p = vec2(uv.x, uv.y * ratio);
  vec3 color = mix(uTop, uBottom, smoothstep(0.0, 1.0, uv.y));

  // The light falls at a slant and slides with the shelf.
  vec2 q = vec2(p.x + p.y * 0.42 + uShift * 0.015, p.y - p.x * 0.16);
  float gust = sin(uTime * 0.31) + 0.6 * sin(uTime * 0.53 + 1.7);
  vec2 pane = vec2(q.x * 1.25 - 0.28, q.y * 0.92 - 0.12);
  vec2 cell = abs(fract(pane) - 0.5);
  float edge = 0.055;
  float frame = (1.0 - smoothstep(0.42, 0.42 + edge, cell.x)) * (1.0 - smoothstep(0.43, 0.43 + edge, cell.y));
  float window = frame * smoothstep(-0.25, 0.1, pane.x) * smoothstep(2.35, 1.9, pane.x) *
      smoothstep(-0.2, 0.15, pane.y) * smoothstep(2.4, 1.7, pane.y);

  vec2 wind = vec2(gust * 0.05 + 0.03 * noise(p * 3.0 + uTime * 0.25), 0.03 * sin(uTime * 0.7 + p.y * 4.0));
  float near = leaves(q * 3.4 + wind * 2.4 + vec2(0.0, 0.4), 0.10);
  float far = leaves(q * 5.2 + wind * 1.4 + vec2(4.2, 1.1), 0.17);
  float light = window * (1.0 - 0.80 * near) * (1.0 - 0.46 * far);

  color *= 1.0 - 0.065 * (1.0 - light);
  color = mix(color, uGlow, light * 0.42);
  // The grain of the paper.
  color += (hash(FlutterFragCoord().xy) - 0.5) * 0.010;
  fragColor = vec4(color, 1.0);
}
