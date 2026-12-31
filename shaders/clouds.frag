#version 460 core
#include <flutter/runtime_effect.glsl>

// Drifting clouds: two layers of noise bent by a third, lit from one side.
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
    p = mat2(1.6, 1.2, -1.2, 1.6) * p + 3.1;
    amp *= 0.5;
  }
  return sum;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  float ratio = uSize.y / uSize.x;
  vec2 p = vec2(uv.x, uv.y * ratio);
  vec3 sky = mix(uTop, uBottom, smoothstep(0.0, 0.85, uv.y));

  float t = uTime * 0.012;
  // Far clouds are flatter and slower than near ones.
  vec2 far = vec2(p.x * 1.5 + t + uShift * 0.02, p.y * 3.6 - t * 0.2);
  far += 0.35 * fbm(far * 1.4 + t);
  float high = smoothstep(0.46, 0.86, fbm(far + 7.0));

  vec2 near = vec2(p.x * 1.1 + t * 2.2 + uShift * 0.06, p.y * 2.1);
  near += 0.55 * fbm(near * 1.1 - t * 1.4);
  float dens = fbm(near);
  float low = smoothstep(0.44, 0.78, dens);
  // The side away from the sun is a little darker.
  float lit = clamp((dens - fbm(near + vec2(0.10, 0.12))) * 3.2 + 0.72, 0.0, 1.0);

  vec3 white = vec3(1.0, 0.995, 0.985);
  vec3 shade = mix(uTop, white, 0.62);
  vec3 color = mix(sky, mix(sky, white, 0.72), high * 0.7);
  color = mix(color, mix(shade, white, lit), low * 0.92);

  float sun = exp(-3.2 * length((uv - vec2(0.86, 0.10)) * vec2(1.0, ratio * 0.8)));
  color += uGlow * sun * 0.30;
  fragColor = vec4(color, 1.0);
}
