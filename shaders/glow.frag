#version 460 core
#include <flutter/runtime_effect.glsl>

// Out-of-focus lights in slow fog, behind rain, petals and fireflies.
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
  float ratio = uSize.y / uSize.x;
  vec2 p = vec2(uv.x + uShift * 0.02, uv.y * ratio);
  vec3 color = mix(uTop, uBottom, smoothstep(0.0, 1.0, uv.y));
  float t = uTime * 0.03;
  float fog = noise(p * 1.6 + vec2(t, -t * 0.4)) * 0.6 + noise(p * 3.4 - vec2(t * 1.3, 0.0)) * 0.4;
  // On a light ground the lights tint it, where adding would wash it out.
  float light = smoothstep(0.35, 0.75, dot(uTop, vec3(0.333)));
  color += uGlow * 0.10 * fog * smoothstep(0.95, 0.25, uv.y) * (1.0 - 0.9 * light);
  for (int i = 0; i < 9; i++) {
    float k = float(i);
    vec2 at = vec2(hash(vec2(k, 1.7)) * 1.3 - 0.15,
        (0.10 + 0.46 * hash(vec2(k, 5.1))) * ratio);
    at += 0.03 * vec2(sin(t * 3.0 + k * 2.1), cos(t * 2.3 + k));
    float size = 0.05 + 0.11 * hash(vec2(k, 9.3));
    float d = length(p - at);
    float disc = (1.0 - smoothstep(size * 0.62, size, d)) * (0.75 + 0.25 * smoothstep(0.0, size, d));
    float beat = 0.65 + 0.35 * sin(t * 4.0 + k * 1.3);
    float amount = disc * beat * (0.05 + 0.07 * hash(vec2(k, 3.3)));
    color = mix(color + uGlow * amount, mix(color, uGlow, amount * 4.0), light);
  }
  color += (hash(FlutterFragCoord().xy) - 0.5) * 0.012;
  fragColor = vec4(color, 1.0);
}
