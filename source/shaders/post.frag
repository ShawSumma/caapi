#version 450

#include "target.h"
#include "srgb.h"

const float CONTRAST = 0.15;
const float VIGNETTE_STRENGTH = 0.22;
const float VIGNETTE_FROM = 0.4;
const float VIGNETTE_TO = 0.85;
const float BAND_STEP = 1.0 / 255.0;
const vec3 HASH_DIRECTION = vec3(12.9898, 78.233, 37.719);
const float HASH_SCALE = 43758.5453;
const float GLARE_CORE_SHARE = 0.12;
const float GLARE_TAIL_SHARE = 0.06;
const float SHOULDER = 0.8;
const float WHITENED_SHARE = 0.5;

layout(location = 0) out vec4 color;
layout(location = 1) out vec4 kept;

BOUND(0, 0) uniform sampler2D scene;
BOUND(0, 1) uniform sampler2D previous;
BOUND(0, 2) uniform sampler2D glare_core;
BOUND(0, 3) uniform sampler2D glare_tail;

PUSH_BEGIN
    PUSHED float afterimage;
    PUSHED float gain;
PUSH_END

float softened(float level) {
    float room = 1.0 - SHOULDER;
    float over = (level - SHOULDER) / room;
    return SHOULDER + room * over / (1.0 + over);
}

vec3 shouldered(vec3 exposed) {
    float most = max(exposed.r, max(exposed.g, exposed.b));
    if (most <= SHOULDER) {
        return exposed;
    }
    float kept = softened(most) / most;
    return mix(exposed * kept, vec3(softened(most)), WHITENED_SHARE * (1.0 - kept));
}

float hashed(vec2 pixel) {
    return fract(sin(dot(vec3(pixel, 0.0), HASH_DIRECTION)) * HASH_SCALE);
}

vec3 graded(vec3 seen, vec2 pixel, vec2 size) {
    vec3 rich = clamp(seen, 0.0, 1.0);
    vec3 curved = mix(rich, rich * rich * (3.0 - 2.0 * rich), CONTRAST);
    vec2 centered = (pixel - 0.5 * size) / size.y;
    float shade = 1.0 - VIGNETTE_STRENGTH * smoothstep(VIGNETTE_FROM, VIGNETTE_TO, length(centered));
    return decoded(clamp(encoded(curved * shade) + (hashed(pixel) - 0.5) * BAND_STEP, 0.0, 1.0));
}

vec3 glare_at(vec2 at) {
    return GLARE_CORE_SHARE * texture(glare_core, at).rgb + GLARE_TAIL_SHARE * texture(glare_tail, at).rgb;
}

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    vec2 shown = vec2(textureSize(previous, 0));
    vec2 at = gl_FragCoord.xy / shown;
    vec3 seen = texture(scene, at).rgb;
    if (afterimage > 0.0) {
        seen = mix(seen, texelFetch(previous, pixel, 0).rgb, afterimage);
    }
    kept = vec4(seen, 1.0);
    color = vec4(graded(shouldered(gain * (seen + glare_at(at))), gl_FragCoord.xy, shown), 1.0);
}
