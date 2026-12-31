#version 460 core
#include <flutter/runtime_effect.glsl>

// The band of the Milky Way; the stars themselves are drawn over it.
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

float fbm(vec2 p) {
  float sum = 0.0;
  float amp = 0.5;
  for (int i = 0; i < 5; i++) {
    sum += amp * noise(p);
    p = mat2(1.6, 1.2, -1.2, 1.6) * p + 1.7;
    amp *= 0.5;
  }
  return sum;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float ratio = uSize.y / uSize.x;
  vec2 p = vec2(uv.x - 0.5 + uShift * 0.012, (uv.y - 0.36) * ratio);
  vec3 color = mix(uTop, uBottom, smoothstep(0.0, 1.0, uv.y));
  float turn = -0.92;
  vec2 q = mat2(cos(turn), -sin(turn), sin(turn), cos(turn)) * p;
  float t = uTime * 0.006;
  float cloud = fbm(vec2(q.x * 1.5 + t, q.y * 2.6 - t));
  float across = q.y + (cloud - 0.5) * 0.34;
  float band = exp(-across * across * 13.0);
  float dust = smoothstep(0.42, 0.72, fbm(vec2(q.x * 2.4 - t * 2.0, q.y * 5.2) + 4.0));
  vec3 warm = vec3(0.86, 0.66, 0.78);
  vec3 light = mix(uGlow, warm, smoothstep(0.35, 0.75, fbm(q * 2.1 + 9.0)));
  color += light * band * (0.16 + 0.34 * cloud) * (1.0 - 0.72 * dust);
  color += uGlow * exp(-abs(uv.y - 0.72) * 7.0) * 0.05;
  color += (hash(FlutterFragCoord().xy) - 0.5) * 0.012;
  fragColor = vec4(color, 1.0);
}
