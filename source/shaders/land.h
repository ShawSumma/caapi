#if !defined(LAND_H)
#define LAND_H

#include "common.h"
#include "scene.h"

const float LAND_NONE = 1e30;
const float LAND_ABSENT = -1024.0;
#define LAND_FARTHEST (0.5 * asinh(sqrt(3.4028234e38)))
const uint LAND_PLANES = 4u;
const uint LAND_MAP_STEPS = 64u;
const uint LAND_MAP_HALVINGS = 8u;
const float LAND_MAP_SPAN = 1.5;
const float LAND_LEAST_FACING = 1e-6;

#if defined(GL_ES)
    uniform highp sampler2D land_map;
    #define LAND_TEXEL(slot, around, ring) texelFetch(land_map, ivec2(int(around), int((slot) * land_map_rings + (ring))), 0)
#else
    BOUND(1, 0) readonly restrict buffer LandTexels {
        vec4 land_texels[];
    };
    #define LAND_TEXEL(slot, around, ring) land_texels[((slot) * land_map_rings + (ring)) * land_map_azimuths + (around)]
#endif

vec4 land_point(vec4 toward, float time) {
    float shown = min(time, LAND_FARTHEST);
    return eye * cosh(shown) + toward * sinh(shown);
}

bool is_land_plane(uint index) {
    return ((land_mapped >> index) & 1u) == 1u;
}

uint land_crossings(float along, float rising, float level, inout float times[4], uint count) {
    float lead = along + rising;
    float trail = along - rising;
    float square = level * level - along * along + rising * rising;
    uint found = count;
    if (abs(lead) < LEAST_LEAD) {
        if (level != 0.0 && trail / (2.0 * level) > 1.0) {
            times[found] = log(trail / (2.0 * level));
            found += 1u;
        }
    } else if (!(square < 0.0)) {
        float kept = level + sqrt(square);
        if (level < 0.0) {
            kept = level - sqrt(square);
        }
        float first = kept / lead;
        if (first > 1.0) {
            times[found] = log(first);
            found += 1u;
        }
        if (kept != 0.0 && trail / kept > 1.0) {
            times[found] = log(trail / kept);
            found += 1u;
        }
    }
    return found;
}

float land_crossing(float along, float rising, float level, float from) {
    float times[4] = float[4](0.0, 0.0, 0.0, 0.0);
    uint count = land_crossings(along, rising, level, times, 0u);
    float first = LAND_NONE;
    for (uint index = 0u; index < count; index++) {
        if (times[index] > from) {
            first = min(first, times[index]);
        }
    }
    return first;
}

float land_horosphere(float over, float rising) {
    float inside = 1.0 - (over * over - rising * rising);
    if (inside < 0.0) {
        return LAND_NONE;
    }
    float first = (over - rising) / (1.0 + sqrt(inside));
    if (first > 1.0) {
        return log(first);
    }
    if (!(over + rising > LAND_LEAST_FACING * over)) {
        return LAND_NONE;
    }
    float second = (1.0 + sqrt(inside)) / (over + rising);
    if (!(second > 1.0)) {
        return LAND_NONE;
    }
    return log(second);
}

float land_floor(uint plane) {
    if (land_bottoms[plane].w > 0.0) {
        return -land_bottoms[plane].w;
    }
    return min(land_map_ranges[plane].y, 0.0);
}

float land_present(vec4 texel) {
    if (texel.w > LAND_ABSENT) {
        return 1.0;
    }
    return 0.0;
}

vec4 land_map_at(uint slot, vec4 at) {
    float apart = acosh(max(at.w / sqrt(1.0 + at.z * at.z), 1.0));
    float ring = min(apart / land_map_step, float(land_map_rings - 1u));
    uint inner = min(uint(ring), land_map_rings - 2u);
    float outward = clamp(ring - float(inner), 0.0, 1.0);
    float around = fract(atan(at.y, at.x) / (2.0 * PI)) * float(land_map_azimuths);
    uint first = min(uint(around), land_map_azimuths - 1u);
    uint second = (first + 1u) % land_map_azimuths;
    float aside = clamp(around - float(first), 0.0, 1.0);
    vec4 texels[4] = vec4[4](LAND_TEXEL(slot, first, inner), LAND_TEXEL(slot, second, inner), LAND_TEXEL(slot, first, inner + 1u), LAND_TEXEL(slot, second, inner + 1u));
    float weights[4] = float[4]((1.0 - aside) * (1.0 - outward), aside * (1.0 - outward), (1.0 - aside) * outward, aside * outward);
    vec4 sum = vec4(0.0);
    float total = 0.0;
    for (int index = 0; index < 4; index++) {
        float weight = weights[index] * land_present(texels[index]);
        sum += weight * texels[index];
        total += weight;
    }
    if (!(total > 0.0)) {
        return vec4(0.0, 0.0, 0.0, LAND_ABSENT);
    }
    return sum / total;
}

float land_map_gap(uint slot, vec4 at) {
    return asinh(at.z) - land_map_at(slot, at).w;
}

float land_map_time(uint slot, vec4 range, vec4 start, vec4 toward) {
    float from = far_loaded;
    if (!(land_map_gap(slot, start * cosh(from) + toward * sinh(from)) > 0.0)) {
        return from;
    }
    float entered = from;
    if (start.z * cosh(from) + toward.z * sinh(from) > sinh(range.x)) {
        entered = land_crossing(start.z, toward.z, sinh(range.x), from);
    }
    if (!(entered < LAND_FARTHEST)) {
        return LAND_NONE;
    }
    float until = min(min(land_crossing(start.z, toward.z, sinh(range.y), entered), entered + LAND_MAP_SPAN * float(land_map_rings) * land_map_step), LAND_FARTHEST);
    float step = (until - entered) / float(LAND_MAP_STEPS);
    float above = entered;
    float below = LAND_NONE;
    uint taken = 1u;
    while (taken <= LAND_MAP_STEPS && !(below < LAND_NONE)) {
        float time = entered + float(taken) * step;
        if (land_map_gap(slot, start * cosh(time) + toward * sinh(time)) > 0.0) {
            above = time;
        } else {
            below = time;
        }
        taken += 1u;
    }
    if (!(below < LAND_NONE)) {
        vec4 last = start * cosh(until) + toward * sinh(until);
        return land_crossing(start.z, toward.z, sinh(land_map_at(slot, last).w), until);
    }
    for (uint halving = 0u; halving < LAND_MAP_HALVINGS; halving++) {
        float middle = 0.5 * (above + below);
        if (land_map_gap(slot, start * cosh(middle) + toward * sinh(middle)) > 0.0) {
            above = middle;
        } else {
            below = middle;
        }
    }
    return below;
}

vec4 land_toward(vec2 slope) {
    vec4 toward = view_ray(slope);
    float nearest = LAND_NONE;
    uint chosen = 0u;
    bool underside = false;
    for (uint plane = 0u; plane < LAND_PLANES; plane++) {
        if (is_land_plane(plane)) {
            vec4 normal = land_normals[plane];
            float along = minkowski(normal, eye);
            float rising = minkowski(normal, toward);
            vec4 under = land_unders[plane];
            bool below = under.x > 0.0;
            float time = LAND_NONE;
            if (under.w > 0.0) {
                time = land_horosphere(-along, -rising);
            } else if (below) {
                time = land_crossing(along, rising, sinh(-under.x), 0.0);
            } else if (asinh(along) > land_floor(plane)) {
                time = land_map_time(uint(land_map_ranges[plane].z), land_map_ranges[plane], land_maps[plane] * eye, land_maps[plane] * toward);
            }
            if (time < nearest) {
                nearest = time;
                chosen = plane;
                underside = below;
            }
        }
    }
    if (!(nearest < LAND_NONE)) {
        return vec4(0.0);
    }
    vec3 color = land_bottoms[chosen].rgb;
    if (!underside) {
        color = land_map_at(uint(land_map_ranges[chosen].z), land_maps[chosen] * land_point(toward, nearest)).rgb;
    }
    return vec4(seen_color(color), 1.0);
}

vec4 land_behind(vec2 slope, float farthest) {
    vec4 land = vec4(0.0);
    if (!(farthest < 1.0) && land_mapped != 0u) {
        land = land_toward(slope);
    }
    return far_behind(slope, farthest, land);
}

#endif
