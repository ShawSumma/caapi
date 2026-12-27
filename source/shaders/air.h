#if !defined(AIR_H)
#define AIR_H

#include "common.h"
#include "scene.h"

const float LAND_NONE = 1e30;
const uint LAND_PLANES = 8u;
const float SKY_FARTHEST = 40.0;
const uint SKY_STEPS = 12u;
const float SKY_SPAN_LEAST = 3.0;
const float SKY_SPAN_SCALES = 5.0;
const float DEEPEST_LOOK = 0.9999999;
const float OPEN_DEPTH = 1.5;
const float GROUND_SHARE = 0.35;
const float HIGH_SHARE = 0.3;
const float DEEP_AROUND = 0.4;
const float CORNER_SHADE = 0.2;
const float SEA_STEP = 0.1;
const float SEA_SLACK = 0.01;
const float COARSE_SEA_SLACK = 0.07;
const float SEA_CELL = 0.05;
const float GROUNDS_BLEND = 2.5;
const uint LIT_BITS = 8u;
const uint LIT_PER_WORD = 4u;
const float OVERLAP_POWER = 4.0;
const vec3 DARK_LIGHT = vec3(0.12, 0.13, 0.15);
const float DIM_LIGHT = 0.5;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

vec3 dark_light() {
    return DARK_LIGHT * dark_sight;
}

vec3 drawn_in_dark(vec3 leaving, vec3 arriving) {
    float bright = smoothstep(dot(DARK_LIGHT, LUMA), DIM_LIGHT, dot(arriving, LUMA));
    return mix(leaving, vec3(dot(dark_look.rgb, leaving)), dark_look.w * (1.0 - bright));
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

bool has_air(uint plane) {
    return land_bands[plane].y > land_bands[plane].x;
}

float time_of(float stretch, float farthest) {
    return clamp(log(max(stretch, LEAST_LEAD)), 0.0, farthest);
}

float look_between(float lead, float trail, float level, float farthest) {
    float square = level * level - lead * trail;
    if (!(square > 0.0)) {
        return 0.0;
    } else {
        float kept = level + sqrt(square);
        if (level < 0.0) {
            kept = level - sqrt(square);
        }
        return abs(time_of(kept / lead, farthest) - time_of(trail / kept, farthest));
    }
}

float look_under(float along, float rising, float level, float farthest) {
    float lead = along + rising;
    float trail = along - rising;
    if (abs(lead) < LEAST_LEAD) {
        lead = LEAST_LEAD;
    }
    if (lead > 0.0) {
        return look_between(lead, trail, level, farthest);
    } else {
        return farthest - look_between(lead, trail, level, farthest);
    }
}

bool has_deep(uint plane) {
    return land_deep_bands[plane].y > land_deep_bands[plane].x;
}

vec3 glow_along(vec3 air, vec4 band, float along, float rising) {
    float within = look_under(along, rising, sinh(band.y), SKY_FARTHEST) - look_under(along, rising, sinh(band.x), SKY_FARTHEST);
    return air * max(within, 0.0) / (band.y - band.x);
}

struct Looked {
    vec3 seen;
    vec3 crossed;
};

void look_through(uint plane, float along, float rising, float time, float width, inout Looked looked) {
    float height = max(asinh(along * cosh(time) + rising * sinh(time)), 0.0);
    vec3 reach = land_reaches[plane].rgb;
    float vapor_scale = land_vapors[plane].w;
    vec3 taken = land_vapors[plane].rgb * (exp(-height / vapor_scale) * width / vapor_scale);
    looked.seen += land_airs[plane].rgb * exp(-(looked.crossed + 0.5 * taken)) * (exp(-height / reach) * width / reach);
    looked.crossed += taken;
}

vec3 air_seen(uint plane, float along, float rising) {
    Looked looked = Looked(vec3(0.0), vec3(0.0));
    float lowest = 0.0;
    bool grounded = along > 0.0 && -rising >= along;
    if (along > 0.0 && rising < 0.0) {
        lowest = min(atanh(min(min(-rising, along) / max(-rising, along), DEEPEST_LOOK)), SKY_FARTHEST);
        for (uint index = SKY_STEPS; index > 0u; index--) {
            float far_share = float(index) / float(SKY_STEPS);
            float near_share = float(index - 1u) / float(SKY_STEPS);
            float begins = lowest * (1.0 - far_share * far_share);
            float ends = lowest * (1.0 - near_share * near_share);
            look_through(plane, along, rising, 0.5 * (begins + ends), ends - begins, looked);
        }
    }
    if (!grounded) {
        float span = min(SKY_SPAN_LEAST + SKY_SPAN_SCALES * land_airs[plane].w, SKY_FARTHEST - lowest);
        for (uint index = 0u; index < SKY_STEPS; index++) {
            float near_share = float(index) / float(SKY_STEPS);
            float far_share = float(index + 1u) / float(SKY_STEPS);
            float begins = lowest + span * near_share * near_share;
            float ends = lowest + span * far_share * far_share;
            look_through(plane, along, rising, 0.5 * (begins + ends), ends - begins, looked);
        }
    }
    return looked.seen;
}

vec3 overlapping(vec3 glow) {
    return pow(max(glow, vec3(0.0)), vec3(OVERLAP_POWER));
}

vec3 overlapped(vec3 sum) {
    return pow(sum, vec3(1.0 / OVERLAP_POWER));
}

vec3 sky_along(vec4 from, vec4 toward) {
    vec3 sum = vec3(0.0);
    for (uint plane = 0u; plane < LAND_PLANES; plane++) {
        float along = minkowski(land_normals[plane], from);
        float rising = minkowski(land_normals[plane], toward);
        if (has_air(plane) && land_bands[plane].w > 0.0) {
            sum += overlapping(land_bands[plane].w * air_seen(plane, along, rising));
        }
        if (has_deep(plane) && land_deep_bands[plane].w > 0.0) {
            sum += overlapping(land_deep_bands[plane].w * glow_along(land_deeps[plane].rgb, land_deep_bands[plane], along, rising));
        }
    }
    return overlapped(sum);
}

float light_beneath(float over, float upward) {
    float spread = cosh(clamp(over, 0.0, SKY_FARTHEST));
    return (1.0 - upward) / (spread * spread);
}

vec3 light_in_deep(uint plane, vec4 point, vec4 outward) {
    vec2 band = lit_bands[plane].zw;
    float along = minkowski(lit_normals[plane], point);
    float height = asinh(along);
    float upward = 0.5 + 0.5 * clamp(minkowski(lit_normals[plane], outward) / sqrt(1.0 + along * along), -1.0, 1.0);
    float above = clamp((band.y - height) / (band.y - band.x), 0.0, 1.0);
    float around = mix(1.0 - above, above, upward);
    return lit_deeps[plane].rgb * mix(light_beneath(height - band.y, upward), mix(DEEP_AROUND, 1.0, around), clamp(band.y - height, 0.0, 1.0));
}

vec3 light_from(uint plane, vec4 point, vec4 outward) {
    vec2 band = lit_bands[plane].xy;
    float along = minkowski(lit_normals[plane], point);
    float height = asinh(along);
    float upward = 0.5 + 0.5 * clamp(minkowski(lit_normals[plane], outward) / sqrt(1.0 + along * along), -1.0, 1.0);
    float under = clamp((band.y - height) / (band.y - band.x), 0.0, 1.0);
    float dip = tanh(max(height, 0.0));
    float buried = tanh(min(height - min(band.x, 0.0) + OPEN_DEPTH, 0.0));
    float sky = mix(upward, 1.0, HIGH_SHARE * dip * dip);
    float land = GROUND_SHARE * (1.0 - upward);
    return lit_airs[plane].rgb * (under * (1.0 - buried * buried) * min(sky + land, 1.0) + (1.0 - under) * light_beneath(height - band.y, upward));
}

uint lit_plane(uvec2 lit, uint place) {
    uint word = lit.x;
    if (place >= LIT_PER_WORD) {
        word = lit.y;
    }
    return (word >> (LIT_BITS * (place % LIT_PER_WORD))) & LIT_NONE;
}

float distance_from_ground(uint plane, vec4 point) {
    return abs(asinh(minkowski(lit_normals[plane], point)));
}

vec3 day_on(uvec2 lit, vec4 point, vec4 outward) {
    float nearest = LAND_NONE;
    for (uint place = 0u; place < LIT_PER_CHUNK; place++) {
        uint plane = lit_plane(lit, place);
        if (plane != LIT_NONE) {
            nearest = min(nearest, distance_from_ground(plane, point));
        }
    }
    vec3 sum = vec3(0.0);
    for (uint place = 0u; place < LIT_PER_CHUNK; place++) {
        uint plane = lit_plane(lit, place);
        if (plane != LIT_NONE) {
            float share = 1.0 - smoothstep(0.0, GROUNDS_BLEND, distance_from_ground(plane, point) - nearest);
            if (share > 0.0 && lit_bands[plane].y > lit_bands[plane].x) {
                sum += overlapping(share * light_from(plane, point, outward));
            }
            if (share > 0.0 && lit_bands[plane].w > lit_bands[plane].z) {
                sum += overlapping(share * light_in_deep(plane, point, outward));
            }
        }
    }
    if (lit_plane(lit, 0u) == LIT_NONE) {
        return vec3(1.0) - DARK_LIGHT;
    } else {
        return overlapped(sum);
    }
}

uint water_under(uint plane) {
    return word_of(land_waters[plane / 4u], plane % 4u);
}

bool has_sea(uint plane) {
    return land_normals[plane] != vec4(0.0) && water_under(plane) != 0u;
}

vec4 sea_normal(vec4 point, vec4 facing) {
    vec4 normal = facing;
    for (uint plane = 0u; plane < LAND_PLANES; plane++) {
        float along = minkowski(land_normals[plane], point);
        if (has_sea(plane) && abs(asinh(along) - land_bands[plane].z) < SEA_STEP) {
            normal = (land_normals[plane] + point * along) / sqrt(1.0 + along * along);
        }
    }
    return normal;
}

float over_sea(uint plane, vec4 point) {
    return asinh(minkowski(land_normals[plane], point) / sqrt(max(-minkowski(point, point), LEAST_LEAD))) - land_bands[plane].z;
}

uint sea_plane(vec4 wet, vec4 dry, float slack) {
    uint found = LAND_PLANES;
    for (uint plane = 0u; plane < LAND_PLANES; plane++) {
        if (has_sea(plane) && over_sea(plane, wet) < slack && over_sea(plane, dry) > -SEA_SLACK) {
            found = plane;
        }
    }
    return found;
}

uint sea_beside(vec4 wet) {
    uint found = LAND_PLANES;
    for (uint plane = 0u; plane < LAND_PLANES; plane++) {
        if (has_sea(plane) && abs(over_sea(plane, wet)) < SEA_CELL) {
            found = plane;
        }
    }
    return found;
}

float depth_under_sea(vec4 point) {
    float depth = LAND_NONE;
    for (uint plane = 0u; plane < LAND_PLANES; plane++) {
        if (has_sea(plane) && over_sea(plane, point) < 0.0) {
            depth = min(depth, -over_sea(plane, point));
        }
    }
    if (depth < LAND_NONE) {
        return depth;
    } else {
        return 0.0;
    }
}

vec4 laid_on_sea(uint plane, vec4 point) {
    float along = minkowski(land_normals[plane], point);
    float level = land_bands[plane].z;
    return (point - land_normals[plane] * along) * (cosh(level) / sqrt(1.0 + along * along)) + land_normals[plane] * sinh(level);
}

float water_start(vec4 toward) {
    float first = LAND_NONE;
    for (uint plane = 0u; plane < LAND_PLANES; plane++) {
        if (has_sea(plane)) {
            first = min(first, land_crossing(minkowski(land_normals[plane], eye), minkowski(land_normals[plane], toward), sinh(land_bands[plane].z), 0.0));
        }
    }
    if (first < LAND_NONE) {
        return first;
    } else {
        return 0.0;
    }
}

#endif
