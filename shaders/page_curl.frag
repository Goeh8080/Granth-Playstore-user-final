#include <flutter/runtime_effect.glsl>

// Exact eBook page-curl (EB #415, core/shading.ts), ported to Flutter's runtime effect.
// Helpers must not take a sampler argument — SkSL rejects `shader` parameters.
uniform vec2 uSize;
uniform vec2 uCorner;
uniform vec2 uTouch;
uniform float uRadius;
uniform vec3 uPaper;
uniform float uUnder;
uniform vec2 uShadow;
uniform float uSeam;
uniform vec2 uTexSize;
uniform sampler2D uFront;
uniform sampler2D uBack;

out vec4 fragColor;

const float PI = 3.14159265;
const float CREST = 0.80;
const float BACK = 0.965;

bool inside(vec2 p) {
  return p.x >= 0.0 && p.y >= 0.0 && p.x <= uSize.x && p.y <= uSize.y;
}

float outside(vec2 p) {
  vec2 q = max(max(-p, p - uSize), vec2(0.0));
  return length(q);
}

float lightAt(float a) {
  float c = cos(a);
  float base = c >= 0.0 ? mix(CREST, 1.0, c) : mix(CREST, BACK, -c);
  float sheen = 0.05 * exp(-pow((a - 2.35) / 0.4, 2.0));
  return min(1.0, base + sheen);
}

vec4 backside(vec2 src, float light) {
  if (uSeam > 0.0) {
    return vec4(texture(uBack, vec2(uSeam - src.x, src.y) / uTexSize).rgb * light, 1.0);
  }
  vec3 ink = texture(uFront, src / uTexSize).rgb;
  return vec4(mix(uPaper, ink, 0.16) * light, 1.0);
}

void main() {
  vec2 p0 = FlutterFragCoord().xy;
  vec2 off = vec2(uSeam, 0.0);
  vec2 p = p0 - off;
  vec2 v = uCorner - uTouch;
  float L = length(v);
  if (L < 0.5) {
    bool show = inside(p) || (uSeam > 0.0 && p0.x >= 0.0);
    fragColor = show ? texture(uFront, p0 / uTexSize) : vec4(0.0);
    return;
  }
  vec2 n = v / L;
  float r = min(uRadius, L / PI);
  float k = (L - PI * r) * 0.5;
  vec2 o = uTouch + n * k;
  float lifted = smoothstep(0.0, 0.1 * uSize.x, L);
  float fade = lifted * smoothstep(-0.04 * uSize.x, 0.14 * uSize.x, dot(o, n));

  float dq = dot(p - o, n);
  float flapShade = 0.0;
  if (dq < 0.0) {
    vec2 src = p - n * dq + n * (PI * r - dq);
    if (inside(src)) {
      fragColor = backside(src, mix(1.0, BACK, lifted));
      return;
    }
    flapShade = fade * (1.0 - smoothstep(0.0, uShadow.x, outside(src)));
  }

  float d = dot(p - o, n);
  if (d >= 0.0 && d < r) {
    float a = PI - asin(clamp(d / r, 0.0, 1.0));
    vec2 src2 = p - n * d + n * (r * a);
    if (inside(src2)) {
      fragColor = backside(src2, mix(1.0, lightAt(a), lifted));
      return;
    }
  }

  d = dot(p - o, n);
  if (d >= 0.0 && d < r) {
    float a = asin(clamp(d / r, 0.0, 1.0));
    vec2 src1 = p - n * d + n * (r * a);
    if (inside(src1)) {
      vec4 c = texture(uFront, (src1 + off) / uTexSize);
      fragColor = vec4(c.rgb * mix(1.0, lightAt(a), lifted), 1.0);
      return;
    }
  }

  if (!inside(p) && uSeam > 0.0 && p0.x >= 0.0 && p.y >= 0.0 && p.y <= uSize.y) {
    vec4 c = texture(uFront, p0 / uTexSize);
    fragColor = vec4(c.rgb * (1.0 - uShadow.y * flapShade), 1.0);
    return;
  }
  if (!inside(p)) {
    fragColor = vec4(0.0, 0.0, 0.0, uShadow.y * flapShade);
    return;
  }
  d = dot(p - o, n);
  if (d < 0.0) {
    vec4 c = texture(uFront, p0 / uTexSize);
    fragColor = vec4(c.rgb * (1.0 - uShadow.y * flapShade), 1.0);
    return;
  }
  float g = d - r;
  float roll = fade * (1.0 - smoothstep(0.0, r * 4.0, g));
  float shade = 1.0 - 0.3 * roll * roll - 0.64 * uShadow.y * flapShade;
  if (uUnder < 0.5) {
    fragColor = vec4(0.0, 0.0, 0.0, 1.0 - shade);
    return;
  }
  vec4 c = texture(uBack, p0 / uTexSize);
  fragColor = vec4(c.rgb * shade, 1.0);
}
