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

const int CUBE_VERTICES = 36;
const int FIGURE_SIDES = 10;
const int FIGURE_BANDS = 7;
const int PART_VERTICES = FIGURE_SIDES * FIGURE_BANDS * 6;
const int LOW_RINGS = 3;
const int FACE_PART = 6;
const float FACE_SHADE = 0.15;
const float QUARTER_TURN = 1.5707963;
const float LEAST_LIGHT = 0.4;
const vec3 LIGHT_FROM = vec3(0.36, 0.8, -0.48);

const vec3 PART_FROM[7] = vec3[](
    vec3(0.0, 0.72, 0.0), vec3(0.0, 0.08, 0.0), vec3(-0.3, 0.4, 0.0), vec3(0.3, 0.4, 0.0),
    vec3(-0.13, -0.1, 0.0), vec3(0.13, -0.1, 0.0), vec3(-0.09, 0.78, -0.18)
);

const vec3 PART_TO[7] = vec3[](
    vec3(0.0, 0.79, 0.0), vec3(0.0, 0.36, 0.0), vec3(-0.4, -0.08, 0.0), vec3(0.4, -0.08, 0.0),
    vec3(-0.15, -0.9, 0.0), vec3(0.15, -0.9, 0.0), vec3(0.09, 0.78, -0.18)
);

const float PART_RADIUS[7] = float[](0.2, 0.21, 0.08, 0.08, 0.1, 0.1, 0.06);

const ivec2 QUAD[6] = ivec2[](ivec2(0, 0), ivec2(1, 0), ivec2(1, 1), ivec2(1, 1), ivec2(0, 1), ivec2(0, 0));

vec3 figure_point(int index, out vec3 normal) {
    int part = index / PART_VERTICES;
    int within = index % PART_VERTICES;
    int quad = within / 6;
    ivec2 step_over = QUAD[within % 6];
    int side = quad % FIGURE_SIDES + step_over.x;
    int ring = quad / FIGURE_SIDES + step_over.y;
    vec3 from = PART_FROM[part];
    vec3 to = PART_TO[part];
    vec3 axis = normalize(to - from);
    vec3 across = vec3(0.0, 0.0, 1.0);
    if (abs(axis.z) > 0.9) {
        across = vec3(1.0, 0.0, 0.0);
    }
    vec3 first = normalize(cross(axis, across));
    vec3 second = cross(axis, first);
    vec3 center = from;
    int step_up = ring - LOW_RINGS;
    if (ring > LOW_RINGS) {
        center = to;
        step_up = ring - LOW_RINGS - 1;
    }
    float rise = float(step_up) * QUARTER_TURN / float(LOW_RINGS);
    float around = FULL_TURN * float(side) / float(FIGURE_SIDES);
    normal = cos(rise) * (cos(around) * first + sin(around) * second) + sin(rise) * axis;
    return center + PART_RADIUS[part] * normal;
}

void main() {
    vec3 corner;
    vec3 lit = vec3(1.0);
    if (VERTEX_INDEX < CUBE_VERTICES) {
        corner = CORNERS[TRIANGLES[VERTEX_INDEX]];
    } else {
        vec3 normal;
        corner = figure_point(VERTEX_INDEX - CUBE_VERTICES, normal);
        float light = LEAST_LIGHT + (1.0 - LEAST_LIGHT) * max(dot(normal, LIGHT_FROM), 0.0);
        if ((VERTEX_INDEX - CUBE_VERTICES) / PART_VERTICES == FACE_PART) {
            light *= FACE_SHADE;
        }
        lit = vec3(light);
    }
    local = corner;
    sought = float((marker_color >> 24u) == SOUGHT_ALPHA);
    vec4 placed = model * vec4(corner * half_side, 1.0);
    shade = seen_color(pow(written_color(), vec3(SRGB_POWER))) * lit;
    vec4 clip = projection * warped(camera_inverse * placed);
    if (sought > 0.5) {
        vec3 center = model[3].xyz / model[3].w;
        shade = seen_color(rainbow(dot(center, vec3(HUE_SPREAD)) + warp_seconds * HUE_RATE));
        clip.z = clip.w;
    }
    place_clip(clip);
}
