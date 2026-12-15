#version 450

#include "target.h"
#include "common.h"
#include "clip.h"
#include "warp.h"
#include "scene.h"

struct FarLamp {
    vec4 point;
    vec4 color;
};

#if defined(GL_ES)
const int FAR_LAMP_TEXTURE_WIDTH = 4096;

uniform highp sampler2D far_lamp_texture;

FarLamp far_lamp_at(uint index) {
    int texel = 2 * int(index);
    ivec2 first = ivec2(texel % FAR_LAMP_TEXTURE_WIDTH, texel / FAR_LAMP_TEXTURE_WIDTH);
    return FarLamp(texelFetch(far_lamp_texture, first, 0), texelFetch(far_lamp_texture, first + ivec2(1, 0), 0));
}
#else
BOUND(1, 0) readonly restrict buffer FarLamps {
    FarLamp far_lamps[];
};

FarLamp far_lamp_at(uint index) {
    return far_lamps[index];
}
#endif

PUSH_BEGIN
    PUSHED mat4 lamp_model;
    PUSHED float lamp_reach;
    PUSHED float lamp_window;
    PUSHED float lamp_side;
    PUSHED float lamp_least_angle;
PUSH_END

const uint VERTICES_PER_QUAD = 6u;
const vec2 QUAD_CORNERS[6] = vec2[](vec2(-1.0, -1.0), vec2(1.0, -1.0), vec2(1.0, 1.0), vec2(-1.0, -1.0), vec2(1.0, 1.0), vec2(-1.0, 1.0));
const float LEAST_ALONG = 0.9;
const float LEAST_NORM = 1e-30;

STAGE_LINK(0) flat out vec3 lamp_light;

void main() {
    FarLamp lamp = far_lamp_at(uint(VERTEX_INDEX) / VERTICES_PER_QUAD);
    vec2 corner = QUAD_CORNERS[uint(VERTEX_INDEX) % VERTICES_PER_QUAD];
    vec4 seen = camera_inverse * (lamp_model * lamp.point);
    seen = seen / sqrt(max(-minkowski(seen, seen), LEAST_NORM));
    float sinh_apart = length(seen.xyz);
    float apart = asinh(sinh_apart);
    float weight = clamp((lamp_reach - apart) / lamp_window, 0.0, 1.0);
    lamp_light = vec3(0.0);
    if (lamp.color.w == 0.0 || weight <= 0.0) {
        place_clip(vec4(0.0, 0.0, 0.0, 1.0));
    } else {
        float angle = lamp_side / sinh_apart;
        float drawn = max(angle, lamp_least_angle);
        vec3 toward = seen.xyz / sinh_apart;
        vec3 helper = vec3(0.0, 1.0, 0.0);
        if (abs(toward.y) > LEAST_ALONG) {
            helper = vec3(1.0, 0.0, 0.0);
        }
        vec3 across = normalize(cross(toward, helper));
        vec3 upward = cross(toward, across);
        float half_side = 0.5 * drawn * sinh_apart;
        vec4 placed = seen + vec4((across * corner.x + upward * corner.y) * half_side, 0.0);
        lamp_light = seen_color(lamp.color.rgb) * weight * (angle / drawn) * (angle / drawn);
        place_clip(projection * warped(flattened(placed)));
    }
}
