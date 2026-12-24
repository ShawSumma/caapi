#version 450

#include "target.h"
#include "common.h"
#include "clip.h"
#include "warp.h"
#include "scene.h"
#include "air.h"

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

uint water_under(uint plane) {
    return land_waters[plane / 4u][plane % 4u];
}

float water_crossed(uint plane, vec4 at, float apart) {
    float level = sinh(land_bands[plane].z);
    float over = minkowski(land_normals[plane], eye);
    if (water_under(plane) == 0u || minkowski(land_normals[plane], at) >= level) {
        return 0.0;
    } else if (water_eye == water_under(plane)) {
        return apart;
    } else if (over > level) {
        vec4 toward = (at - eye * cosh(apart)) / sinh(apart);
        return max(apart - land_crossing(over, minkowski(land_normals[plane], toward), level, 0.0), 0.0);
    } else {
        return 0.0;
    }
}

vec3 kept_by_water(vec4 at, float apart) {
    vec3 absorbed = vec3(0.0);
    for (uint plane = 0u; plane < LAND_PLANES; plane++) {
        float crossed = water_crossed(plane, at, apart);
        if (crossed > 0.0) {
            absorbed += clear_absorptions[water_under(plane) - 1u].rgb * crossed;
        }
    }
    return exp(-absorbed);
}

void main() {
    FarLamp lamp = far_lamp_at(uint(VERTEX_INDEX) / VERTICES_PER_QUAD);
    vec2 corner = QUAD_CORNERS[uint(VERTEX_INDEX) % VERTICES_PER_QUAD];
    vec4 at = lamp_model * lamp.point;
    vec4 seen = camera_inverse * at;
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
        lamp_light = seen_color(lamp.color.rgb * kept_by_water(at, apart)) * weight * (angle / drawn) * (angle / drawn);
        place_clip(projection * warped(flattened(placed)));
    }
}
