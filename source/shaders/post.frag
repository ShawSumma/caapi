#version 450

#include "target.h"

const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
const float SATURATION = 1.08;
const float CONTRAST = 0.15;
const float VIGNETTE_STRENGTH = 0.22;
const float VIGNETTE_FROM = 0.4;
const float VIGNETTE_TO = 0.85;
const float BAND_STEP = 1.0 / 255.0;
const vec3 HASH_DIRECTION = vec3(12.9898, 78.233, 37.719);
const float HASH_SCALE = 43758.5453;
const float PI = radians(180.0);
const float GOLDEN_ANGLE = PI * (3.0 - sqrt(5.0));
const int BLOOM_TAPS = 32;
const uint ORDER_LEVELS = 2u;
const float BLOOM_REACH = 0.04;
const float BLOOM_STRENGTH = 1.5;

layout(location = 0) out vec4 color;
layout(location = 1) out vec4 kept;

BOUND(0, 0) uniform sampler2D scene;
BOUND(0, 1) uniform sampler2D previous;

PUSH_BEGIN
    PUSHED float afterimage;
PUSH_END

float hashed(vec2 pixel) {
    return fract(sin(dot(vec3(pixel, 0.0), HASH_DIRECTION)) * HASH_SCALE);
}

vec3 graded(vec3 seen, vec2 pixel, vec2 size) {
    float grey = dot(seen, LUMA);
    vec3 rich = clamp(mix(vec3(grey), seen, SATURATION), 0.0, 1.0);
    vec3 curved = mix(rich, rich * rich * (3.0 - 2.0 * rich), CONTRAST);
    vec2 centered = (pixel - 0.5 * size) / size.y;
    float shade = 1.0 - VIGNETTE_STRENGTH * smoothstep(VIGNETTE_FROM, VIGNETTE_TO, length(centered));
    return curved * shade + (hashed(pixel) - 0.5) * BAND_STEP;
}

float ordered(uvec2 pixel) {
    uint order = 0u;
    for (uint level = 0u; level < ORDER_LEVELS; level++) {
        uint x = (pixel.x >> level) & 1u;
        uint y = (pixel.y >> level) & 1u;
        order = order * 4u + 2u * (x ^ y) + y;
    }
    return (float(order) + 0.5) / float(1u << (2u * ORDER_LEVELS));
}

vec3 bloom_around(vec2 pixel, ivec2 size) {
    float reach = BLOOM_REACH * float(size.y);
    float turned = ordered(uvec2(pixel)) * GOLDEN_ANGLE;
    vec3 light = vec3(0.0);
    float weights = 0.0;
    for (int tap = 0; tap < BLOOM_TAPS; tap++) {
        float out_share = sqrt((float(tap) + 0.5) / float(BLOOM_TAPS));
        float angle = float(tap) * GOLDEN_ANGLE + turned;
        ivec2 at = clamp(ivec2(pixel + out_share * reach * vec2(cos(angle), sin(angle))), ivec2(0), size - 1);
        vec4 lit = texelFetch(scene, at, 0);
        float weight = 1.0 - out_share;
        light += lit.rgb * lit.a * weight;
        weights += weight;
    }
    return light / weights;
}

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    ivec2 size = textureSize(scene, 0);
    vec2 shown = vec2(textureSize(previous, 0));
    vec2 at = gl_FragCoord.xy / shown;
    vec3 seen = mix(texture(scene, at).rgb, texelFetch(previous, pixel, 0).rgb, afterimage);
    kept = vec4(seen, 1.0);
    color = vec4(graded(seen + BLOOM_STRENGTH * bloom_around(at * vec2(size), size), gl_FragCoord.xy, shown), 1.0);
}
