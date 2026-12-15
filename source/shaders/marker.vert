#version 450

#include "target.h"
#include "common.h"
#include "face.h"
#include "clip.h"
#include "warp.h"
#include "scene.h"
#include "air.h"

const float SRGB_POWER = 2.2;
const uint LOOK_BLOCK = 1u;
const uint LOOK_SOUGHT = 3u;
const float FULL_TURN = 6.2831853;
const vec3 HUE_PHASES = vec3(0.0, 0.33, 0.67);
const int VERTICES_PER_SIDE = 6;
const uint CORNERS_PER_SIDE = 4u;
const uint OCCLUSION_BITS = 2u;
const uint OCCLUSION_MASK = (1u << OCCLUSION_BITS) - 1u;
const uint OCCLUSION_LEVELS = OCCLUSION_MASK;
const float OCCLUSION_DARKEST = 0.05;
const uint CORNERS_PER_WORD = 32u / OCCLUSION_BITS;

const vec3 CORNERS[8] = vec3[](
    vec3(-1, -1, -1), vec3(1, -1, -1), vec3(-1, 1, -1), vec3(1, 1, -1),
    vec3(-1, -1, 1), vec3(1, -1, 1), vec3(-1, 1, 1), vec3(1, 1, 1)
);

const int TRIANGLES[36] = int[](
    0, 1, 3, 3, 2, 0,
    4, 6, 7, 7, 5, 4,
    0, 4, 5, 5, 1, 0,
    2, 3, 7, 7, 6, 2,
    0, 2, 6, 6, 4, 0,
    1, 5, 7, 7, 3, 1
);

STAGE_LINK(0) out vec3 shade;
STAGE_LINK(1) flat out uint look;
STAGE_LINK(2) out vec3 local;
STAGE_LINK(3) out vec3 brightness;
STAGE_LINK(4) flat out uint material;
STAGE_LINK(5) out vec4 world_point;

const uint LOOK_LENSED = 4u;

PUSH_BEGIN
    PUSHED mat4 model;
    PUSHED vec3 low_corner;
    PUSHED uint marker_look;
    PUSHED vec3 high_corner;
    PUSHED uint marker_color;
    PUSHED uvec2 marker_occlusion;
    PUSHED uint marker_material;
PUSH_END

#if defined(GL_ES)
    const float CHANNEL_MOST = 255.0;

    vec3 written_color() {
        return vec3(float(marker_color & 255u), float((marker_color >> 8u) & 255u), float((marker_color >> 16u) & 255u)) / CHANNEL_MOST;
    }
#else
    vec3 written_color() {
        return unpackUnorm4x8(marker_color).rgb;
    }
#endif

vec3 rainbow(float turn) {
    return 0.5 + 0.5 * cos(FULL_TURN * (turn + HUE_PHASES));
}

float corner_occlusion(int side, int axis, vec3 corner) {
    vec4 signs = vec4(corner, 0.0);
    uint along = uint(part_of(signs, uint((axis + 1) % 3)) > 0.0) | uint(part_of(signs, uint((axis + 2) % 3)) > 0.0) << 1u;
    uint number = uint(side) * CORNERS_PER_SIDE + along;
    uint level = (word_of(uvec4(marker_occlusion, 0u, 0u), number / CORNERS_PER_WORD) >>(OCCLUSION_BITS * (number % CORNERS_PER_WORD))) & OCCLUSION_MASK;
    return mix(OCCLUSION_DARKEST, 1.0, float(level) / float(OCCLUSION_LEVELS));
}

void main() {
    vec3 corner = CORNERS[TRIANGLES[VERTEX_INDEX]];
    int side = VERTEX_INDEX / VERTICES_PER_SIDE;
    int axis = 2 - side / 2;
    local = corner;
    look = marker_look;
    vec4 placed = model * vec4(mix(low_corner, high_corner, 0.5 + 0.5 * corner), 1.0);
    material = marker_material;
    world_point = placed;
    shade = seen_color(pow(written_color(), vec3(SRGB_POWER)));
    brightness = vec3(1.0);
    if (marker_look == LOOK_BLOCK) {
        vec3 sky = air_irradiance(placed, cross4(placed, column_of(model, uint((axis + 1) % 3)), column_of(model, uint((axis + 2) % 3))));
        brightness = pow(corner_occlusion(side, axis, corner), corner_power) * (sky + vec3(air_floor));
    }
    vec4 clip = projection * warped(flattened(camera_inverse * placed));
    if (marker_look == LOOK_SOUGHT) {
        vec4 center = model * vec4(0.5 * (low_corner + high_corner), 1.0);
        shade = seen_color(rainbow(dot(center.xyz / center.w, vec3(sought_hue_spread)) + warp_seconds * sought_hue_rate));
        clip.z = clip.w;
    } else if (marker_look == LOOK_LENSED) {
        clip.z = clip.w;
    }
    place_clip(clip);
}
