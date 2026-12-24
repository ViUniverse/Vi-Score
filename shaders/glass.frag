#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

// Flutter tự điền uSize và uBackdrop: ảnh cả màn hình, có thể thừa một viền đều
// quanh ảnh nếu đã làm mờ trước đó. Các giá trị khác tính bằng điểm ảnh thật.
uniform vec2 uSize;
uniform vec2 uScreen;
uniform vec2 uOrigin;
uniform vec2 uGlass;
uniform float uRadius;
uniform float uEdge;
uniform float uPull;
uniform sampler2D uBackdrop;

out vec4 fragColor;

float sdf(vec2 p, vec2 halfSize, float radius) {
  vec2 q = abs(p) - halfSize + radius;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

vec4 backdrop(vec2 at) {
  vec2 uv = clamp(at / uSize, 0.0, 1.0);
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBackdrop, uv);
}

void main() {
  vec2 at = FlutterFragCoord().xy;
  vec2 margin = (uSize - uScreen) * 0.5;
  // Ảnh nền không phải cả màn hình thì không biết mép kính ở đâu, nên giữ
  // nguyên hình thay vì bẻ sai chỗ.
  if (min(margin.x, margin.y) < -1.0 || max(margin.x, margin.y) > 200.0) {
    fragColor = backdrop(at);
    return;
  }
  vec2 halfSize = uGlass * 0.5;
  vec2 p = at - margin - uOrigin - halfSize;
  float d = min(sdf(p, halfSize, uRadius), 0.0);
  // 0 ở lòng kính, 1 ở mép. Mặt cắt là một phần tư đường tròn, nên hình gần như
  // đứng yên ở lòng kính rồi bị kéo gấp vào ngay sát mép.
  float t = clamp(1.0 + d / uEdge, 0.0, 1.0);
  float bend = 1.0 - sqrt(1.0 - t * t);
  const vec2 e = vec2(1.0, 0.0);
  vec2 normal = vec2(
    sdf(p + e.xy, halfSize, uRadius) - sdf(p - e.xy, halfSize, uRadius),
    sdf(p + e.yx, halfSize, uRadius) - sdf(p - e.yx, halfSize, uRadius));
  normal /= max(length(normal), 0.001);
  vec4 color = backdrop(at - normal * bend * uPull);
  // Màu phía sau đậm lên một chút, nếu không kính trông như lớp sữa.
  float gray = dot(color.rgb, vec3(0.213, 0.715, 0.072));
  color.rgb = clamp(mix(vec3(gray), color.rgb, 1.2), 0.0, 1.0);
  fragColor = color;
}
