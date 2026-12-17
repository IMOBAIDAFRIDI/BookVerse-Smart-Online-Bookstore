#version 460 core
#include <flutter/runtime_effect.glsl>

// Animated volumetric nebula (domain-warped fractal noise) rendered on the GPU.
uniform vec2 uSize;
uniform float uTime;
uniform vec2 uCam;      // camera offset from the pointer
uniform vec4 uColA;     // brand
uniform vec4 uColB;     // accent
uniform vec4 uColC;     // background
uniform float uStrength;

out vec4 fragColor;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
  float v = 0.0, a = 0.5;
  for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; }
  return v;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / uSize;
  vec2 p = (uv - 0.5) * vec2(uSize.x / uSize.y, 1.0) * 2.2 + uCam * 0.6;
  float t = uTime * 0.035;
  // domain warping gives the swirling, cloud-like depth
  vec2 q = vec2(fbm(p + t), fbm(p + vec2(5.2, 1.3) - t));
  vec2 r = vec2(fbm(p + 3.5 * q + vec2(1.7, 9.2) + t * 1.5), fbm(p + 3.5 * q + vec2(8.3, 2.8) - t * 1.2));
  float n = fbm(p + 3.0 * r);
  vec3 col = mix(uColC.rgb, uColA.rgb, smoothstep(0.25, 0.85, n));
  col = mix(col, uColB.rgb, smoothstep(0.55, 1.0, length(r) * n));
  // bright filaments + vignette
  col += uColB.rgb * pow(clamp(n * 1.25 - 0.35, 0.0, 1.0), 4.0) * 0.6;
  float vig = smoothstep(1.45, 0.25, length((uv - 0.5) * vec2(1.4, 1.0)));
  float a = clamp(uStrength * (0.35 + 0.65 * n) * vig, 0.0, 1.0);
  fragColor = vec4(col * a, a);
}
