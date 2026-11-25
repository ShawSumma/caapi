#version 450

#include "target.h"
#include "common.h"
#include "clip.h"
#include "warp.h"

const float SRGB_POWER = 2.2;
const uint SOUGHT_ALPHA = 127u;
const float HUE_SPREAD = 4.0;
const float HUE_RATE = 0.3;
const float FULL_TURN = 6.2831853;
const vec3 HUE_PHASES = vec3(0.0, 0.33, 0.67);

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
STAGE_LINK(1) flat out float sought;
STAGE_LINK(2) out vec3 local;

PUSH_BEGIN
    PUSHED mat4 model;
    PUSHED float half_side;
    PUSHED uint marker_color;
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

void main() {
    vec3 corner = CORNERS[TRIANGLES[VERTEX_INDEX]];
    local = corner;
    sought = float((marker_color >> 24u) == SOUGHT_ALPHA);
    vec4 placed = model * vec4(corner * half_side, 1.0);
    shade = pow(written_color(), vec3(SRGB_POWER));
    vec4 clip = projection * warped(camera_inverse * placed);
    if (sought > 0.5) {
        vec3 center = model[3].xyz / model[3].w;
        shade = rainbow(dot(center, vec3(HUE_SPREAD)) + warp_seconds * HUE_RATE);
        clip.z = clip.w;
    }
    place_clip(clip);
}
