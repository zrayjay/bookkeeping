#include <flutter/runtime_effect.glsl>

uniform vec2 u_size;
uniform float u_magnify;
uniform float u_refract;
uniform float u_dark;
uniform sampler2D u_texture;

out vec4 frag_color;

vec2 to_uv(vec2 uv) {
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return clamp(uv, vec2(0.001), vec2(0.999));
}

vec4 sample_backdrop(vec2 uv) {
  return texture(u_texture, to_uv(uv));
}

void main() {
  vec2 uv = FlutterFragCoord().xy / max(u_size, vec2(1.0));
  vec2 centered = uv * 2.0 - 1.0;
  float radius = length(centered);
  vec4 passthrough = sample_backdrop(uv);

  float mag = max(u_magnify, 1.0);
  vec2 magnified = vec2(0.5) + (uv - vec2(0.5)) / mag;

  float edge = smoothstep(0.34, 1.0, radius);
  vec2 dir = centered / max(radius, 0.0001);
  magnified += dir * edge * edge * u_refract;

  vec4 glass = sample_backdrop(magnified);
  vec2 frost = vec2(1.15) / max(u_size, vec2(1.0));
  glass += sample_backdrop(magnified + vec2(frost.x, 0.0));
  glass += sample_backdrop(magnified - vec2(frost.x, 0.0));
  glass += sample_backdrop(magnified + vec2(0.0, frost.y));
  glass += sample_backdrop(magnified - vec2(0.0, frost.y));
  glass *= 0.2;

  float chroma = edge * 0.01;
  glass.r = sample_backdrop(magnified + dir * chroma).r;
  glass.b = sample_backdrop(magnified - dir * chroma).b;

  float luma = dot(glass.rgb, vec3(0.299, 0.587, 0.114));
  glass.rgb = mix(vec3(luma), glass.rgb, 1.08);

  float frostFill = mix(0.42, 0.24, u_dark);
  glass.rgb = mix(glass.rgb, vec3(1.0), frostFill);

  float top_light = smoothstep(1.0, -0.2, centered.y) * 0.03;
  float spec = pow(max(0.0, 1.0 - length(centered - vec2(-0.32, -0.5))), 5.0) * 0.05;
  glass.rgb += vec3((top_light + spec) * mix(1.0, 0.7, u_dark));

  float rim = smoothstep(0.78, 0.96, radius) * (1.0 - smoothstep(0.96, 1.05, radius));
  float rim_lit = 0.3 + 0.7 * max(0.0, dot(normalize(vec2(-0.55, -0.8)), dir));
  glass.rgb += vec3(rim * rim_lit * mix(0.12, 0.08, u_dark));

  float inside = 1.0 - smoothstep(0.98, 1.08, radius);
  glass.rgb = clamp(glass.rgb, 0.0, 1.0);
  glass.a = 1.0;
  frag_color = mix(passthrough, glass, inside);
}
